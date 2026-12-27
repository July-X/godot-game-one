"""Alternate two prepared project directories, checking identical combat before comparing timings."""
import argparse
import json
import os
from pathlib import Path
import statistics
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PROBE = "tests/battle_performance_probe"
STAGES = ("cruise", "barrage", "homing", "beam")
WORK = ("frames", "peak_active", "shots", "hits", "hp")
METRICS = {stage: ("p50_ms", "p95_ms", "p99_ms", "over_budget", "draws") for stage in STAGES}
METRICS.update(entry0=("elapsed_ms",), pickups=("controls", "p50_us", "p95_us"),
               return2=("nodes", "orphans", "static_mib"))


def replay(project, log, window, dwell):
    flags = (["--windowed", "--resolution", "1280x720", "--disable-vsync", "--audio-driver", "Dummy"]
             if window else ["--headless"])
    command = [os.environ.get("GODOT", "godot"), "--path", str(project), *flags, "--fixed-fps", "60",
               "--quit-after", "8000", f"res://{PROBE}.tscn"]
    if dwell:
        command.extend(["--", "dwell"])
    with log.open("x") as output:
        result = subprocess.run(command, cwd=project, stdout=output, stderr=subprocess.STDOUT, timeout=240)
    text = log.read_text(encoding="utf-8")
    if (result.returncode or "[PERF] SUMMARY failed=0" not in text or "ERROR:" in text
            or "ObjectDB instances leaked" in text):
        raise SystemExit(f"Performance replay failed, inspect {log}")
    rows = [json.loads(line[7:]) for line in text.splitlines() if line.startswith("[PERF] {")]
    data = {row["stage"]: row for row in rows}
    if window and any(data[stage]["rendered"] != data[stage]["frames"] for stage in STAGES):
        raise SystemExit(f"Window stopped rendering during {log}. Keep it visible and rerun.")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New or empty directory for logs and summary")
    parser.add_argument("--baseline", type=Path, help="Imported comparison project with the same probe")
    parser.add_argument("--runs", type=int, default=3, help="Runs per revision")
    parser.add_argument("--window", action="store_true")
    parser.add_argument("--dwell", action="store_true", help="Wait three real seconds at the title")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    projects = {"current": ROOT}
    if args.baseline:
        for suffix in (".gd", ".tscn"):
            name = PROBE + suffix
            if (args.baseline / name).read_bytes() != (ROOT / name).read_bytes():
                parser.error(f"Use the same {name} on both sides")
        projects = {"baseline": args.baseline.resolve(), **projects}
    args.output.mkdir(exist_ok=True, parents=True)
    samples = {key: [] for key in projects}
    expected = None
    for index in range(args.runs):
        for key in (reversed(projects) if index % 2 else projects):
            log = args.output / f"{key}-{index + 1}.log"
            data = replay(projects[key], log, args.window, args.dwell)
            work = {stage: [data[stage][field] for field in WORK] for stage in STAGES}
            if expected is not None and expected != work:
                raise SystemExit(f"Different combat workload in {log}: {expected} != {work}")
            expected = work
            samples[key].append(data)
            print(log.name, "OK", flush=True)
    medians = {
        key: {stage: {field: statistics.median(run[stage][field] for run in runs) for field in fields}
              for stage, fields in METRICS.items()} for key, runs in samples.items()
    }
    report = dict(window=args.window, dwell=args.dwell, runs=args.runs, medians=medians, samples=samples)
    with (args.output / "summary.json").open("x") as output:
        json.dump(report, output, indent=2)
    print(json.dumps(medians, indent=2))


if __name__ == "__main__":
    main()
