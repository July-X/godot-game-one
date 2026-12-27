"""Exercise the local preview without changing real imports or starting a window."""
import hashlib
import io
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from scripts import dev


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


if __name__ == "__main__":
    unittest.main()
