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
from threading import Event, Thread
import time
from zipfile import BadZipFile, ZipFile

ROOT = Path(__file__).resolve().parents[1]
ENGINE = os.environ.get("GODOT", "godot")
LIVE = "res://tests/live_flight.tscn"
IMPORTS = {".png", ".svg", ".wav", ".ogg", ".webp", ".ttf", ".otf"}
SOURCES = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".import"}
WATCHED = tuple(IMPORTS | SOURCES)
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
             *ROOT.glob("tests/live_flight.*")]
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
               "--max-fps", "60", LIVE, "--", "watch"]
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
                    state = re.fullmatch(r"\[LIVE\] ready mode=(AUTO|TOUCH|DESKTOP) muted=(true|false)\s*", line)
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

    def check(self):
        if not self.done.wait(timeout=45):
            raise RuntimeError("预览启动超时")
        if self.error:
            raise RuntimeError(self.error)
        if self.proc.poll() is not None:
            raise RuntimeError("预览在交接前退出")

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


def watch(sound, touch):
    default_state = ("TOUCH" if touch else "AUTO", not sound)
    active = None
    seen = snapshot()
    pending = 0.0
    checked = None
    try:
        while active is None or active.proc.poll() is None:
            current = snapshot()
            if current != seen:
                seen = current
                pending = time.monotonic() + .65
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
                    candidate.check()
                    if active and active.proc.poll() is not None:
                        break
                    # A newer edit arrived during startup. Don't replace a working window with stale code.
                    if snapshot() != seen:
                        continue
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
            time.sleep(.35)
        return active.proc.returncode
    finally:
        if active:
            active.stop()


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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("task", choices=["live", "check", "play", *EXPORTS], default="live", nargs="?")
    parser.add_argument("--sound", action="store_true", help="start live preview with audio")
    parser.add_argument("--touch", action="store_true", help="start live preview with mouse as one finger")
    args = parser.parse_args()
    if not shutil.which(ENGINE):
        parser.error("Set GODOT to the Godot 4.6 executable")
    if args.task == "live":
        return watch(args.sound, args.touch)
    if args.task in EXPORTS:
        export(args.task)
        return 0
    if needs_import(snapshot()):
        run("--import", timeout=180)
    if args.task == "play":
        return subprocess.call([ENGINE, "--path", str(ROOT)], cwd=ROOT)
    subprocess.run([sys.executable, str(ROOT / "tests/dev_probe.py")], check=True)
    # Run independent scenes in pairs. Leave room for an open preview and editor.
    probes = ("curve_probe", "wave_probe", "combat_balance_probe", "mobile_check",
              "steering_probe", "ordinary_enemy_death_probe", "live_flight_probe")
    with ThreadPoolExecutor(max_workers=2) as pool:
        checks = [pool.submit(run, "--scene", "res://scenes/main.tscn", "--quit-after", "20")]
        checks += [pool.submit(run, "--fixed-fps", "60", f"res://tests/{name}.tscn", probe=True)
                   for name in probes]
        for check in checks:
            check.result()
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
    except (OSError, RuntimeError, subprocess.SubprocessError, BadZipFile) as exc:
        sys.exit(f"[dev] {exc}")
