"""Local Godot iteration. Run from any directory with Python 3.9+."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from threading import Event, Thread
import time
from zipfile import BadZipFile, ZipFile

ROOT = Path(__file__).resolve().parents[1]
ENGINE = os.environ.get("GODOT", "godot")
LIVE = "res://tests/live_flight.tscn"
OUTPOST = "res://tests/live_outpost.tscn"
IMPORTS = {".png", ".svg", ".wav", ".ogg", ".webp", ".ttf", ".otf"}
SOURCES = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".import"}
WATCHED = tuple(IMPORTS | SOURCES)
FOCUS = {
    "controls": ("mobile_check", "steering_probe", "live_flight_probe", "flight_menu_probe"),
    "performance": ("homing_probe", "flight_diagnostics_probe", "elite_shield_probe", "formation_visual_probe"),
    "rewards": ("star_jobs_probe", "flight_paint_probe", "asteroid_probe",
                "late_draft_probe", "evolution_preview_probe", "outpost_profile_probe", "outpost_probe"),
    "audio": ("battle_music_probe", "combat_feedback_probe"),
    "trials": ("trial_routes_probe", "laser_trial_probe"),
}
EXPORTS = {
    "apk": ("Android", "SpaceBulletHell-debug.apk"),
    "mac": ("macOS", "SpaceBulletHell-macOS-debug.zip"),
}


def run(*args, timeout=60, probe=False):
    """Godot can report script errors even with a zero process exit status."""
    start = time.monotonic()
    proc = subprocess.run([ENGINE, "--headless", "--path", str(ROOT), *args],
                          cwd=ROOT, text=True, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, timeout=timeout)
    summary = next((line for line in proc.stdout.splitlines() if "SUMMARY pass=" in line), "")
    if proc.returncode or "ERROR:" in proc.stdout or (probe and not re.search(r"pass=[1-9]\d* failed=0\b", summary)):
        print(proc.stdout, file=sys.stderr)
        reason = f"exit={proc.returncode}" if proc.returncode else "引擎报错或缺少通过记录"
        raise RuntimeError(f"Godot {reason} {' '.join(args)}")
    print(f"[dev] {time.monotonic()-start:.2f}s {' '.join(args)} {summary}".rstrip(), flush=True)


def snapshot():
    paths = [ROOT / "project.godot", ROOT / "icon.svg", ROOT / "icon.svg.import",
             *ROOT.glob("tests/live_flight.*"), *ROOT.glob("tests/live_outpost.*")]
    stamps = {}
    for folder in ("scripts", "scenes", "assets"):
        for root, _, names in os.walk(ROOT / folder):
            paths.extend(Path(root, name) for name in names if name.endswith(WATCHED))
    for path in paths:
        try:
            stat = path.stat()
            stamps[path] = (stat.st_mtime_ns, stat.st_size)
        except FileNotFoundError:
            continue  # Editor atomic save. The next poll will see the replacement.
    return stamps


def needs_import(files):
    # Godot preserves the .import timestamp on identical regenerated artwork.
    # Compare against the engine's source checksum only for newer originals.
    for path, (mtime, _) in files.items():
        if path.suffix not in IMPORTS:
            continue
        meta = Path(str(path) + ".import")
        if meta not in files:
            return True
        match = re.search(r'^path="res://(.+)"$', meta.read_text(encoding="utf-8"), re.M)
        if not match:
            return True
        resource = ROOT / match[1]
        if not resource.is_file():
            return True
        built = resource.stat().st_mtime_ns
        if files[meta][0] > built + 1_000_000_000:
            return True
        if mtime > built:
            info = resource.with_suffix(".md5")
            checksum = hashlib.md5(path.read_bytes(), usedforsecurity=False).hexdigest()
            if not info.is_file() or f'source_md5="{checksum}"' not in info.read_text():
                return True
    return False


class Preview:
    """Let the real window do the startup check, loading the battle only once."""

    def __init__(self, mode, muted):
        self.state = (mode, muted)
        self.done = Event()
        self.error = "预览提前退出"
        cmd = [ENGINE, "--path", str(ROOT), "--windowed", "--resolution", "960x540",
               "--max-fps", "60", OUTPOST if mode == "OUTPOST" else LIVE, "--", "watch"]
        if mode != "AUTO":
            cmd.append(mode.lower())
        if not muted:
            cmd.append("sound")
        self.proc = subprocess.Popen(cmd, cwd=ROOT, text=True, errors="replace",
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        self.reader = Thread(target=self._read_output, daemon=True)
        self.reader.start()

    def _read_output(self):
        # Keep draining the pipe after startup so a long play session can't block Godot.
        try:
            with self.proc.stdout as lines:
                for line in lines:
                    print(line, end="", flush=True)
                    state = re.fullmatch(r"\[LIVE\] ready mode=(AUTO|TOUCH|DESKTOP|OUTPOST) muted=(true|false)\s*", line)
                    if state:
                        self.state = state[1], state[2] == "true"
                    if not self.done.is_set():
                        if "ERROR:" in line:
                            self.error = line.strip()
                            self.done.set()
                        elif line.strip() == "[LIVE] checked":
                            self.error = None
                            self.done.set()
        finally:
            self.done.set()

    def check(self, expected=None):
        deadline = time.monotonic() + 45
        while not self.done.wait(timeout=.2):
            if expected is not None and snapshot() != expected:
                return False
            if time.monotonic() >= deadline:
                raise RuntimeError("预览启动超时")
        if expected is not None and snapshot() != expected:
            return False
        if self.error:
            raise RuntimeError(self.error)
        if self.proc.poll() is not None:
            raise RuntimeError("预览在交接前退出")
        return True

    def stop(self):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=4)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait()
        self.reader.join(timeout=1)


def import_required(previous, current):
    # Check once after the save burst. Editor atomic saves often replace all
    # generated originals even when only one new clip was actually changed.
    if previous is None:
        return needs_import(current)
    changed = {p for p in previous.keys() | current.keys() if previous.get(p) != current.get(p)}
    if any(p.suffix == ".import" or (p.suffix in IMPORTS and p not in current) for p in changed):
        return True
    return any(p.suffix in IMPORTS for p in changed) and needs_import(current)


def watch(sound, touch, outpost=False):
    default_state = ("OUTPOST" if outpost else "TOUCH" if touch else "AUTO", not sound)
    active = None
    seen = snapshot()
    pending = 0.0
    checked = None
    try:
        while active is None or active.proc.poll() is None:
            current = snapshot()
            if current != seen:
                seen = current
                pending = time.monotonic() + .25
            if pending is not None and time.monotonic() >= pending:
                pending = None
                candidate = None
                try:
                    if import_required(checked, seen):
                        run("--import", timeout=180)
                        seen = snapshot()
                    checked = seen
                    if active and active.proc.poll() is not None:
                        break
                    start = time.monotonic()
                    candidate = Preview(*(active.state if active else default_state))
                    if not candidate.check(seen):
                        print("[dev] 检测到新保存，取消过时预览", flush=True)
                        continue
                    if active and active.proc.poll() is not None:
                        break
                    if active:
                        active.stop()
                    active = candidate
                    print(f"[dev] 试飞已切换 {time.monotonic()-start:.2f}s", flush=True)
                except (OSError, RuntimeError, subprocess.TimeoutExpired) as error:
                    print(f"[dev] {error} · 修复后保存以重试", file=sys.stderr)
                    if active is None:
                        return 1
                finally:
                    if candidate and candidate is not active:
                        candidate.stop()
            time.sleep(.25)
        return active.proc.returncode
    finally:
        if active:
            active.stop()


def check_bluetooth_apk(archive):
    # A template reinstall can leave the source tree intact but remove plugin registration.
    # Android's compiled manifest can store its string pool as either UTF-8 or UTF-16LE.
    manifest = archive.read("AndroidManifest.xml")

    def contains(value):
        return any(value.encode(encoding) in manifest for encoding in ("utf-8", "utf-16-le"))

    required = ("org.godotengine.plugin.v2.FlightRadio", "com.godot.game.harmony.FlightRadioPlugin",
                "android.permission.BLUETOOTH_CONNECT", "android.permission.BLUETOOTH_SCAN",
                "android.permission.BLUETOOTH_ADVERTISE")
    if not all(map(contains, required)):
        raise RuntimeError("安装包缺少蓝牙插件注册或附近设备权限，请核对 AndroidManifest.xml")
    for permission in ("INTERNET", "ACCESS_NETWORK_STATE", "ACCESS_WIFI_STATE", "CHANGE_WIFI_MULTICAST_STATE"):
        if contains("android.permission." + permission):
            raise RuntimeError(f"蓝牙直连包带有网络权限 {permission}，请检查导出预设和清单")

    missing = {"FlightRadioPlugin", "FlightChannel", "NearbyDevices"}
    callbacks = {"radioReveal", "radioVisibility", "radioSearch", "radioResults", "radioStopSearch",
                 "radioPendingBytes", "flightVitals"}
    for entry in archive.namelist():
        if re.fullmatch(r"classes\d*\.dex", entry):
            code = archive.read(entry)
            missing = {name for name in missing if f"Lcom/godot/game/harmony/{name};".encode() not in code}
            callbacks = {name for name in callbacks if name.encode() not in code}
            if not missing and not callbacks:
                return
    raise RuntimeError("安装包缺少蓝牙组件 " + ", ".join(sorted(missing | callbacks)))


def export(task):
    preset, name = EXPORTS[task]
    target = ROOT / ".godot/dev" / name
    target.parent.mkdir(parents=True, exist_ok=True)
    previous = target.stat().st_mtime_ns if target.exists() else None
    run("--export-debug", preset, str(target), timeout=900)
    if not target.is_file() or target.stat().st_mtime_ns == previous:
        raise RuntimeError(f"Export did not produce a new {target}")
    with ZipFile(target) as archive:
        broken = archive.testzip()
        if broken:
            raise RuntimeError(f"Bad entry in {target}: {broken}")
        if any(path.startswith(("assets/tests/", "assets/addons/gamedev_ai/")) for path in archive.namelist()):
            raise RuntimeError("Development files in Android build. Check exclude_filter.")
        if task == "apk":
            check_bluetooth_apk(archive)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("task", choices=["live", "check", "play", *EXPORTS], default="live", nargs="?")
    parser.add_argument("--sound", action="store_true", help="start live preview with audio")
    view = parser.add_mutually_exclusive_group()
    view.add_argument("--touch", action="store_true", help="start live preview with mouse as one finger")
    view.add_argument("--outpost", action="store_true", help="preview station with a temporary inventory")
    parser.add_argument("--focus", choices=FOCUS, help="run one group of checks")
    args = parser.parse_args()
    if args.focus and args.task != "check":
        parser.error("--focus requires check")
    if not shutil.which(ENGINE):
        parser.error("Set GODOT to the Godot 4.6 executable")
    if args.task == "live":
        return watch(args.sound, args.touch, args.outpost)
    if args.task in EXPORTS:
        export(args.task)
        return 0
    if needs_import(snapshot()):
        run("--import", timeout=180)
    if args.task == "play":
        return subprocess.call([ENGINE, "--path", str(ROOT)], cwd=ROOT)
    subprocess.run([sys.executable, str(ROOT / "tests/dev_probe.py")], check=True)
    # Run independent scenes in pairs. Leave room for an open preview and editor.
    probes = FOCUS[args.focus] if args.focus else (
        "curve_probe", "wave_probe", "combat_balance_probe", "ordinary_enemy_death_probe",
        *FOCUS["controls"], *FOCUS["rewards"])
    with ThreadPoolExecutor(max_workers=2) as pool:
        checks = []
        if not args.focus:
            checks.append(pool.submit(run, "--scene", "res://scenes/main.tscn", "--quit-after", "20"))
        elif args.focus == "performance":
            checks.append(pool.submit(run, "res://tests/battle_performance_probe.tscn", "--", "preload",
                                      timeout=120, probe=True))
        for name in probes:
            timing = () if name == "battle_music_probe" else ("--fixed-fps", "60")
            views = ((), ("--", "--wide")) if args.focus == "trials" else ((),)
            for view in views:
                checks.append(pool.submit(run, *timing, f"res://tests/{name}.tscn", *view,
                                          timeout=240 if name == "trial_routes_probe" else 60, probe=True))
        for check in checks:
            check.result()
    if args.focus == "performance":
        # 先收完并行检查，避免其他 Godot 进程影响本轮耗时。每次独立留档。
        parent = ROOT / ".godot/dev"
        parent.mkdir(parents=True, exist_ok=True)
        folder = Path(tempfile.mkdtemp(prefix="performance-", dir=parent))
        print(f"[dev] 本轮性能记录保存在 {folder.relative_to(ROOT)}", flush=True)
        subprocess.run([sys.executable, str(ROOT / "tests/run_battle_performance_probe.py"),
                        str(folder), "--runs", "1"], cwd=ROOT, check=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
    except (OSError, RuntimeError, subprocess.SubprocessError, BadZipFile) as exc:
        sys.exit(f"[dev] {exc}")
