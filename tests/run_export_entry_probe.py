"""Time the first real title button in isolated macOS export copies."""
import argparse
import json
import os
from pathlib import Path
import plistlib
import shutil
import statistics
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
ACTIONS = ("Single", "Multiplayer", "Outpost")
NAME = "Starport Entry Lab"


def run(cmd, log, timeout, env=None):
    with log.open("x") as stream:
        result = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT, env=env, timeout=timeout)
    text = log.read_text()
    if result.returncode or "ERROR:" in text or "ObjectDB instances leaked" in text:
        raise RuntimeError(f"Entry replay failed, inspect {log}")
    return text


def build(project, output, tag):
    """Use the same preset and timing script on both versions. Never edit a player's project."""
    staging = output / f"{tag}-source"
    staging.mkdir()
    for folder in ("assets", "scenes", "scripts"):
        shutil.copytree(project / folder, staging / folder, ignore=shutil.ignore_patterns("__pycache__"))
    for path in (staging / "assets").rglob("*.png"):
        with path.open("rb") as image:
            if image.read(8) != b"\x89PNG\r\n\x1a\n":
                raise ValueError(f"Missing asset or unexpanded Git LFS pointer: {path}")
    (staging / "tests").mkdir()
    for name in ("export_entry_probe.gd", "audio_drain.gd"):
        shutil.copy2(ROOT / "tests" / name, staging / "tests" / name)
    config = (project / "project.godot").read_text()
    original = 'config/name="Space Bullet Hell"'
    if config.count(original) != 1 or "config/use_custom_user_dir=true" in config:
        raise ValueError("Unrecognized user directory configuration")
    config = config.replace(original, f'config/name="{NAME}"')
    pos = config.index("\n[", config.index("[autoload]"))
    config = config[:pos] + 'EntryProbe="*res://tests/export_entry_probe.gd"\n' + config[pos:]
    (staging / "project.godot").write_text(config)
    presets = (ROOT / "export_presets.cfg").read_text().replace("tests/*,addons/", "addons/")
    presets = presets.replace('bundle_identifier="com.gamedev.spacebullethell"',
                              'bundle_identifier="com.gamedev.spacebullethell.entrylab"')
    (staging / "export_presets.cfg").write_text(presets)
    engine = [os.getenv("GODOT", "godot"), "--headless", "--path", str(staging)]
    run([*engine, "--import"], output / f"{tag}-import.log", 180)
    app = output / f"{tag}.app"
    run([*engine, "--export-release", "macOS", str(app)], output / f"{tag}-export.log", 240)
    contents = app / "Contents"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    if info["CFBundleIdentifier"] != "com.gamedev.spacebullethell.entrylab":
        raise ValueError(f"Unexpected application identifier in {app}")
    return contents / "MacOS" / info["CFBundleExecutable"]


def measure(binary, output, tag, action, index):
    sandbox = output / f"{tag}-{action}-{index}-home"
    sandbox.mkdir()
    log = output / f"{tag}-{action}-{index}.log"
    text = run([str(binary), "--windowed", "--resolution", "1280x720", "--disable-vsync",
                "--audio-driver", "Dummy", "--", action], log, 40,
               dict(os.environ, HOME=str(sandbox), CFFIXED_USER_HOME=str(sandbox)))
    rows = [json.loads(line.removeprefix("[EXPORT_ENTRY] ")) for line in text.splitlines()
            if line.startswith("[EXPORT_ENTRY] ")]
    if len(rows) != 1 or rows[0]["action"] != action:
        raise RuntimeError(f"Expected one completed entry, inspect {log}")
    return rows[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--runs", type=int, default=3)
    opts = parser.parse_args()
    if sys.platform != "darwin" or opts.runs < 1:
        parser.error("Use macOS and at least one run")
    dest = opts.output.resolve()
    projects = {"current": ROOT}
    if opts.baseline:
        projects = {"baseline": opts.baseline.resolve(), **projects}
    if any(src in (dest, *dest.parents) for src in projects.values()) or (dest.exists() and any(dest.iterdir())):
        parser.error("Pass an empty output directory outside the projects")
    dest.mkdir(parents=True, exist_ok=True)
    builds = {tag: build(src, dest, tag) for tag, src in projects.items()}
    samples = {tag: {key: [] for key in ACTIONS} for tag in builds}
    for action in ACTIONS:
        for index in range(opts.runs):
            for tag in reversed(builds) if index % 2 else builds:
                row = measure(builds[tag], dest, tag, action, index)
                samples[tag][action].append(row)
                print(tag, action, index, row, flush=True)
    medians = {
        tag: {key: {k: statistics.median(r[k] for r in rows) for k in rows[0] if k.endswith("_ms")}
              for key, rows in data.items()} for tag, data in samples.items()
    }
    (dest / "summary.json").write_text(json.dumps(dict(samples=samples, medians=medians), indent=2))
    print(json.dumps(medians, indent=2))


if __name__ == "__main__":
    main()
