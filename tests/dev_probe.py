"""Exercise the local preview without changing real imports or starting a window."""
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from scripts import dev
from check_flight_soak import compare, summarize
from run_battle_performance_probe import slow_frames


class TrialVersionTest(unittest.TestCase):
    def test_menu_and_export_versions_agree(self):
        project = (dev.ROOT / "project.godot").read_text(encoding="utf-8").splitlines()
        presets = (dev.ROOT / "export_presets.cfg").read_text(encoding="utf-8").splitlines()
        version, = (line.split("=", 1)[1] for line in project if line.startswith("config/version="))
        self.assertRegex(version, r'^"\d+\.\d+\.\d+"$')
        for key in ("version/name", "application/short_version", "application/version"):
            self.assertIn(f"{key}={version}", presets)


class PreviewTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        ctx = patch.object(dev, "ROOT", root)
        ctx.start()
        self.addCleanup(ctx.stop)
        self.clip = root / "assets/fx.wav"
        self.clip.parent.mkdir()
        self.clip.write_bytes(b"source")
        self.meta = self.clip.with_suffix(".wav.import")
        self.meta.write_text('path="res://.godot/imported/fx.sample"\n')
        self.sample = root / ".godot/imported/fx.sample"
        self.sample.parent.mkdir(parents=True)
        self.sample.touch()
        checksum = hashlib.md5(self.clip.read_bytes(), usedforsecurity=False).hexdigest()
        self.sample.with_suffix(".md5").write_text(f'source_md5="{checksum}"\n')
        self.clean = dev.snapshot()

    def test_duplicate_material_does_not_import(self):
        self.assertFalse(dev.import_required(None, self.clean))
        timestamp = self.sample.stat().st_mtime + 2
        os.utime(self.clip, (timestamp, timestamp))
        self.assertFalse(dev.import_required(self.clean, dev.snapshot()))

    def test_changed_material_and_missing_cache(self):
        self.clip.write_bytes(b"new sound")
        timestamp = self.sample.stat().st_mtime + 2
        os.utime(self.clip, (timestamp, timestamp))
        self.assertTrue(dev.import_required(self.clean, dev.snapshot()))
        self.sample.unlink()
        self.assertTrue(dev.needs_import(dev.snapshot()))

    def test_metadata_changes_and_removal(self):
        self.meta.write_text('path="res://.godot/imported/fx.sample"\nloop=true\n')
        self.assertTrue(dev.import_required(self.clean, dev.snapshot()))
        self.meta.unlink()
        self.assertTrue(dev.needs_import(dev.snapshot()))
        self.clip.unlink()
        self.assertTrue(dev.import_required(self.clean, dev.snapshot()))

    def test_script_edits_bypass_import_scan(self):
        script = dev.ROOT / "scripts/flight.gd"
        script.parent.mkdir()
        script.touch()
        with patch.object(dev, "needs_import") as scan:
            self.assertFalse(dev.import_required(self.clean, dev.snapshot()))
            scan.assert_not_called()

    def test_engine_exit_zero_is_not_enough(self):
        with patch("sys.stderr", io.StringIO()), patch.object(dev.subprocess, "run") as run:
            for output in ("SCRIPT ERROR: failed", "no summary", "SUMMARY pass=0 failed=0",
                           "SUMMARY pass=20 failed=1", "SUMMARY pass=1 failed=0\nERROR: failed"):
                run.return_value = subprocess.CompletedProcess([], 0, output)
                with self.subTest(output=output), self.assertRaises(RuntimeError):
                    dev.run("--quit", probe=True)

    def test_preview_rejects_errors_and_incomplete_boot(self):
        with patch("sys.stdout", io.StringIO()), patch.object(dev.subprocess, "Popen") as start:
            start.return_value.poll.return_value = None
            for output in ("[LIVE] ready mode=AUTO muted=true\n", "ERROR: bad script\n[LIVE] checked\n"):
                start.return_value.stdout = io.StringIO(output)
                preview = dev.Preview("TOUCH", True)
                with self.subTest(output=output), self.assertRaises(RuntimeError):
                    preview.check()
                preview.stop()

    def test_preview_keeps_last_control_mode_and_sound(self):
        with patch("sys.stdout", io.StringIO()), patch.object(dev.subprocess, "Popen") as start:
            start.return_value.stdout = io.StringIO(
                "[LIVE] ready mode=AUTO muted=true\n[LIVE] checked\n[LIVE] ready mode=DESKTOP muted=false\n")
            start.return_value.poll.return_value = None
            preview = dev.Preview("AUTO", True)
            preview.check()
            preview.stop()
            self.assertEqual(preview.state, ("DESKTOP", False))
            start.return_value.stdout = io.StringIO("[LIVE] checked\n")
            next_window = dev.Preview(*preview.state)
            next_window.check()
            next_window.stop()
            self.assertEqual(start.call_args.args[0][-3:], ["watch", "desktop", "sound"])

    def test_newer_save_during_boot_rejects_stale_window(self):
        # A late error from an obsolete process must not stop the first launch.
        with patch.object(dev.Preview, "__init__", return_value=None):
            preview = dev.Preview("AUTO", True)
        preview.done = dev.Event()
        preview.error = "old syntax error"
        script = dev.ROOT / "scripts/flight.gd"
        script.parent.mkdir()
        script.touch()
        with patch.object(preview.done, "wait", side_effect=[False, True]) as wait:
            self.assertFalse(preview.check(self.clean))
            self.assertEqual(wait.call_count, 1)
            self.assertFalse(preview.check(self.clean))
        preview.done.set()
        with self.assertRaisesRegex(RuntimeError, "old syntax error"):
            preview.check(dev.snapshot())


class PerformanceTest(unittest.TestCase):
    def test_report_keeps_bursts_repeated_frames_and_the_actual_worst_run(self):
        def sample(indices, peak, ms):
            return {"homing": {"frames": 420, "slow_indices": indices, "over_budget": len(indices),
                               "max_index": peak, "max_ms": ms}}

        quiet = sample([], 12, 13.0)
        runs = [quiet, sample([61, 70, 72], 70, 31.0), quiet, sample([61], 61, 38.5), quiet]
        report = slow_frames("baseline", runs, "homing")
        self.assertEqual((report["total"], report["frames"]), (4, 2100))
        self.assertEqual(report["per_run"], [0, 3, 0, 1, 0])
        self.assertEqual(report["repeated"], [{"frame": 61, "runs": 2}])
        self.assertEqual(report["worst"], {"log": "baseline-4.log", "frame": 61, "ms": 38.5})
        self.assertNotIn("elapsed_ms", report)

    def test_slow_frame_totals_preserve_both_thresholds_and_the_whole_interval(self):
        def sample(times):
            return {"homing": {
                "frames": len(times), "slow_indices": [i for i, t in enumerate(times) if t > 16667],
                "over_budget": sum(t > 16667 for t in times), "elapsed_ms": sum(times) / 1000,
                "over_33": sum(t > 33333 for t in times), "over_50": sum(t > 50000 for t in times),
                "max_index": times.index(max(times)), "max_ms": max(times) / 1000,
            }}

        runs = [sample([16667, 33333, 50000]), sample([16668, 33334, 50001])]
        report = slow_frames("current", runs, "homing")
        self.assertEqual((report["frames"], report["elapsed_ms"]), (6, 200.003))
        self.assertEqual((report["total"], report["over_33"], report["over_50"]), (5, 3, 1))

    def test_checks_finish_before_replay_and_logs_do_not_overlap(self):
        reports = []
        completed = set()

        def check_scene(*args, **_kwargs):
            if args[-1] == "preload":
                self.assertEqual(args, ("res://tests/battle_performance_probe.tscn", "--", "preload"))
                self.assertTrue(_kwargs["probe"])
            completed.add(Path(args[-1]).stem)

        def run(cmd, **kwargs):
            if Path(cmd[1]).name != "run_battle_performance_probe.py":
                return
            self.assertEqual(completed, {"homing_probe", "flight_diagnostics_probe", "elite_shield_probe",
                                         "formation_visual_probe", "preload"})
            self.assertEqual(cmd[3:], ["--runs", "1"])
            self.assertTrue(kwargs["check"])
            folder = Path(cmd[2])
            self.assertEqual(folder.parent, dev.ROOT / ".godot/dev")
            self.assertFalse(any(folder.iterdir()))
            (folder / "summary.json").write_text("{}")
            reports.append(folder)

        with tempfile.TemporaryDirectory() as root, patch.object(dev, "ROOT", Path(root)), \
                patch.object(dev.shutil, "which", return_value="godot"), \
                patch.object(dev, "needs_import", return_value=False), patch.object(dev, "run", check_scene), \
                patch.object(dev.subprocess, "run", run), patch("sys.stdout", io.StringIO()), \
                patch.object(sys, "argv", ["dev.py", "check", "--focus", "performance"]):
            for _ in range(2):
                completed.clear()
                self.assertEqual(dev.main(), 0)
            self.assertEqual(len(set(reports)), 2)
            self.assertTrue(all((p / "summary.json").exists() for p in reports))


class SoakReportTest(unittest.TestCase):
    def rounds(self, host=True, duo=True):
        start = dict(event="takeoff", round=1, duo=duo, host=host, level=1, score=0, orphans=0,
                     time_ms=0, flight_ms=0, frames=0, over_16=0, over_33=0, over_50=0, draft_taps=0,
                     sticks=0, stick_p95_ms=-1, p95_ms=-1, memory_kib=0, peak_kib=0, pss=False,
                     rx=-1, tx=-1, rx_peak=-1, tx_peak=-1, battery_deci_c=-1000, peak_deci_c=-1000)
        sample = dict(start, event="progress", level=5, score=200, time_ms=300_000,
                      flight_ms=300_000, frames=9000, sticks=30, draft_taps=2, over_33=4, over_16=5,
                      stick_p95_ms=4, p95_ms=50, memory_kib=300, peak_kib=340, pss=True)
        if duo:
            sample.update(rx=0, tx=1, rx_peak=0, tx_peak=2)
        result = dict(sample, event="result", score=240, frames=18000, time_ms=600_000, flight_ms=600_000)
        retry = dict(start, round=2, flight_ms=600_000)
        end = dict(result, round=2, event="complete", flight_ms=1_200_000, score=100 if host else 110)
        return [start, sample, result, retry, end]

    def test_android_log_and_json_lines_count_each_round_once(self):
        rows = self.rounds(duo=False)
        raw = list(map(json.dumps, rows))
        log = ["[SOAK] ready (isolated)", "unrelated log"] + ["I godot: [SOAK] " + line for line in raw]
        report = summarize(log)
        self.assertEqual(report, summarize(raw))
        self.assertEqual((report["frames"], report["over_33"], report["draft_taps"]), (36000, 8, 4))
        self.assertEqual(report["stick_p95_ms"], [4, 4])

    def test_missing_end_dirty_restart_and_broken_samples_fail(self):
        rows = self.rounds()
        for bad in (rows[:-1], rows[:2] + rows[3:], rows + [rows[0]], rows[:-1] + [dict(rows[-1], flight_ms=900000)]):
            with self.assertRaises(ValueError):
                summarize(map(json.dumps, bad))
        for key in ("score", "sticks", "rx_peak", "peak_kib", "peak_deci_c", "orphans"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                summarize(map(json.dumps, rows[:3] + [dict(rows[3], **{key: 1}), rows[4]]))
        with self.assertRaises(ValueError):
            summarize(["SCRIPT ERROR: test", *map(json.dumps, rows)])

    def test_compare_only_scores_from_shared_results_in_either_order(self):
        host = summarize(map(json.dumps, self.rounds()))
        rows = self.rounds(host=False)
        guest = summarize(map(json.dumps, rows))
        self.assertEqual(compare(guest, host), 1)
        with self.assertRaises(ValueError):
            compare(guest, guest)
        rows[2]["score"] += 1
        with self.assertRaises(ValueError):
            compare(host, summarize(map(json.dumps, rows)))

    def test_early_peer_keeps_flying_after_local_cutoff(self):
        rows = self.rounds()
        expected = summarize(map(json.dumps, rows))
        rows.append(dict(rows[-1], event="progress", frames=22000, flight_ms=1_230_000, time_ms=630_000))
        self.assertEqual(summarize(map(json.dumps, rows)), expected)

    def test_no_settled_round_is_zero_comparisons(self):
        def one_flight(host):
            rows = self.rounds(host)
            end = dict(rows[-1], round=1, time_ms=1_200_000)
            return summarize(map(json.dumps, [rows[0], end]))

        self.assertEqual(compare(one_flight(True), one_flight(False)), 0)

    def test_invalid_sample_does_not_print_raw_text(self):
        with self.assertRaisesRegex(ValueError, "line 2: truncated") as error:
            summarize(["noise", "I godot: [SOAK] {broken"])
        self.assertNotIn("broken", str(error.exception))


class BluetoothExportTest(unittest.TestCase):
    def check_archive(self, permission="BLUETOOTH_CONNECT", encoding="utf-8", channel=True, discovery=True,
                      search=True, readings=True):
        manifest = ("org.godotengine.plugin.v2.FlightRadio com.godot.game.harmony.FlightRadioPlugin "
                    "android.permission.BLUETOOTH_SCAN android.permission.BLUETOOTH_ADVERTISE "
                    "android.permission." + permission)
        with ZipFile(io.BytesIO(), "w") as apk:
            apk.writestr("AndroidManifest.xml", manifest.encode(encoding))
            apk.writestr("classes.dex", "Lcom/godot/game/harmony/FlightRadioPlugin;")
            if channel:
                apk.writestr("classes3.dex", "Lcom/godot/game/harmony/FlightChannel;")
            if discovery:
                apk.writestr("classes4.dex", "Lcom/godot/game/harmony/NearbyDevices;")
            if search:
                apk.writestr("classes5.dex", "radioReveal radioVisibility radioSearch radioResults radioStopSearch")
            if readings:
                apk.writestr("classes6.dex", "flightVitals radioPendingBytes")
            dev.check_bluetooth_apk(apk)

    def test_missing_device_readings(self):
        with self.assertRaisesRegex(RuntimeError, "flightVitals.*radioPendingBytes"):
            self.check_archive(readings=False)

    def test_multidex_manifest_string_pools(self):
        for encoding in ("utf-8", "utf-16-le"):
            self.check_archive(encoding=encoding)

    def test_missing_radio_or_network_permission(self):
        with self.assertRaisesRegex(RuntimeError, "radioSearch"):
            self.check_archive(search=False)
        with self.assertRaisesRegex(RuntimeError, "NearbyDevices"):
            self.check_archive(discovery=False)
        with self.assertRaisesRegex(RuntimeError, "FlightChannel"):
            self.check_archive(channel=False)
        with self.assertRaisesRegex(RuntimeError, "AndroidManifest"):
            self.check_archive(permission="BLUETOOTH")
        with self.assertRaisesRegex(RuntimeError, "INTERNET"):
            self.check_archive("BLUETOOTH_CONNECT android.permission.INTERNET", "utf-16-le")


if __name__ == "__main__":
    unittest.main()
