"""Alternate two prepared project directories, checking identical combat before comparing timings."""
import argparse
from collections import Counter
import json
import os
from pathlib import Path
import statistics
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PROBE = "tests/battle_performance_probe"
STAGES = ("cruise", "barrage", "homing", "beam", "crossfire")
WORK = ("frames", "peak_active", "shots", "hits", "hp")
STAGE_TOTALS = ("elapsed_ms", "over_33", "over_50")
FRAME_METRICS = ("p50_ms", "p95_ms", "p99_ms", "over_budget", "draws", *STAGE_TOTALS)
RETURN_METRICS = ("nodes", "orphans", "static_mib")
METRICS = {stage: FRAME_METRICS for stage in STAGES}
METRICS.update(entry0=("elapsed_ms",), pickups=("controls", "p50_us", "p95_us"),
               return2=RETURN_METRICS)


def replay(project, log, window, dwell, mode, stages):
    flags = (["--windowed", "--resolution", "1280x720", "--disable-vsync", "--audio-driver", "Dummy"]
             if window else ["--headless"])
    command = [os.environ.get("GODOT", "godot"), "--path", str(project), *flags, "--fixed-fps", "60",
               "--quit-after", "8000", f"res://{PROBE}.tscn"]
    options = (["dwell"] if dwell else []) + ([mode] if mode else [])
    if options:
        command.extend(["--", *options])
    with log.open("x") as output:
        result = subprocess.run(command, cwd=project, stdout=output, stderr=subprocess.STDOUT, timeout=240)
    text = log.read_text(encoding="utf-8")
    if (result.returncode or "[PERF] SUMMARY failed=0" not in text or "ERROR:" in text
            or "ObjectDB instances leaked" in text):
        raise SystemExit(f"Performance replay failed, inspect {log}")
    rows = [json.loads(line[7:]) for line in text.splitlines() if line.startswith("[PERF] {")]
    data = {row["stage"]: row for row in rows}
    if window and any(data[stage]["rendered"] != data[stage]["frames"] for stage in stages):
        raise SystemExit(f"Window stopped rendering during {log}. Keep it visible and rerun.")
    return data


def slow_frames(label, runs, stage):
    """Keep a burst in a single run visible even when the median slow-frame count is zero."""
    rows = [run[stage] for run in runs]
    indices = Counter(i for row in rows for i in row["slow_indices"])
    counts = [row["over_budget"] for row in rows]
    worst = max(range(len(rows)), key=lambda i: rows[i]["max_ms"])
    # 旧回放没有整段用时。不能用百分位估算，也不能把缺失值当成零。
    totals = {}
    if any("elapsed_ms" in row for row in rows):
        totals = {key: sum(row[key] for row in rows) for key in STAGE_TOTALS}
        totals["elapsed_ms"] = round(totals["elapsed_ms"], 3)
    return {
        **totals,
        "frames": sum(row["frames"] for row in rows),
        "total": sum(counts),
        "per_run": counts,
        "repeated": [{"frame": i, "runs": n} for i, n in indices.most_common() if n > 1],
        "worst": {"log": f"{label}-{worst + 1}.log", "frame": rows[worst]["max_index"],
                  "ms": rows[worst]["max_ms"]},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New or empty directory for logs and summary")
    parser.add_argument("--baseline", type=Path, help="Imported comparison project with the same probe")
    parser.add_argument("--runs", type=int, default=3, help="Runs per revision")
    parser.add_argument("--window", action="store_true")
    parser.add_argument("--dwell", action="store_true", help="Wait three real seconds at the title")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--entry", action="store_const", const="entry", dest="mode", help="First launch and immediate return")
    mode.add_argument("--elite", action="store_const", const="elite", dest="mode", help="First elite with rotating armor")
    args = parser.parse_args()
    stages, metrics = STAGES, METRICS
    if args.mode == "entry":
        stages = ()
        metrics = {"entry0": ("elapsed_ms",), "startup": ("title_ms", "active_ms")}
    elif args.mode == "elite":
        stages = ("elite",)
        metrics = {"entry0": METRICS["entry0"], "elite": FRAME_METRICS, "return0": RETURN_METRICS}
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
    for project in projects.values():
        for image in (project / "assets/sprites").rglob("*.png"):
            with image.open("rb") as stream:
                if stream.read(8) != b"\x89PNG\r\n\x1a\n":
                    parser.error(f"Expected a PNG, check Git LFS and reimport: {image}")
    samples = {key: [] for key in projects}
    expected = None
    for index in range(args.runs):
        for key in (reversed(projects) if index % 2 else projects):
            log = args.output / f"{key}-{index + 1}.log"
            data = replay(projects[key], log, args.window, args.dwell, args.mode, stages)
            work = {stage: [data[stage][field] for field in WORK] for stage in stages}
            if expected is not None and expected != work:
                raise SystemExit(f"Different combat workload in {log}: {expected} != {work}")
            expected = work
            samples[key].append(data)
            print(log.name, "OK", flush=True)
    medians = {
        key: {stage: {field: statistics.median(run[stage][field] for run in runs) for field in fields}
              for stage, fields in metrics.items()} for key, runs in samples.items()
    }
    report = dict(window=args.window, dwell=args.dwell, entry=args.mode == "entry",
                  runs=args.runs, medians=medians, samples=samples)
    if stages:
        report["slow_frames"] = {
            key: {stage: slow_frames(key, runs, stage) for stage in stages}
            for key, runs in samples.items()
        }
    with (args.output / "summary.json").open("x") as output:
        json.dump(report, output, indent=2)
    print(json.dumps(medians, indent=2))


if __name__ == "__main__":
    main()
