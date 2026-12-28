"""Check one solo or two paired 20-minute flight_soak_probe logs without loading a player profile."""
import argparse
import json
from pathlib import Path

DURATION_MS = 1_200_000
COUNTERS = ("time_ms", "frames", "over_16", "over_33", "over_50", "sticks", "draft_taps")
READINGS = (("memory_kib", "peak_kib"), ("rx", "rx_peak"),
            ("tx", "tx_peak"), ("battery_deci_c", "peak_deci_c"))
PEAKS = tuple(peak for _, peak in READINGS)


def samples(lines):
    """Accept a process log or the probe's extracted JSON lines. Never echo unrelated lines."""
    for number, raw in enumerate(lines, 1):
        if any(message in raw for message in ("SCRIPT ERROR", "ERROR:", "FATAL EXCEPTION")):
            raise ValueError(f"line {number}: runtime error")
        _, marker, data = raw.partition("[SOAK] ")
        if not marker:
            if not raw.startswith("{"):
                continue
            data = raw
        if data.strip() == "ready (isolated)":
            continue
        try:
            row = json.loads(data)
        except json.JSONDecodeError as exc:
            raise ValueError(f"line {number}: truncated or invalid sample") from exc
        if not isinstance(row, dict):
            raise ValueError(f"line {number}: expected an object")
        yield row


def check_start(row):
    empty = all(row[k] == 0 for k in (*COUNTERS, "score", "memory_kib", "peak_kib"))
    unavailable = all(row[k] == -1 for k in ("rx", "tx", "rx_peak", "tx_peak", "p95_ms", "stick_p95_ms"))
    if not (row["level"] == 1 and empty and unavailable
            and row["battery_deci_c"] == row["peak_deci_c"] == -1000):
        raise ValueError(f"round {row['round']}: previous flight state carried over")


def summarize(lines):
    previous = None
    ends = []
    first_memory = 0
    elapsed = 0
    for row in samples(lines):
        event = row["event"]
        number = len(ends) + 1
        if previous and previous["event"] == "complete":
            # The faster device keeps playing until its partner is done.
            if event == "complete" or (event == "takeoff" and row["round"] == 1):
                raise ValueError("more than one session in this log")
            continue
        if row["round"] != number:
            raise ValueError(f"unexpected round after {len(ends)} completed flights")
        if row["orphans"] or row["flight_ms"] != elapsed + row["time_ms"]:
            raise ValueError(f"round {number}: orphan nodes or inconsistent flight time")
        if previous and (row["duo"], row["host"]) != (previous["duo"], previous["host"]):
            raise ValueError(f"round {number}: mode or role changed")
        starting = previous is None or previous["event"] == "result"
        if starting != (event == "takeoff") or event not in ("takeoff", "progress", "result", "complete"):
            raise ValueError(f"round {number}: missing takeoff or result")
        if starting:
            check_start(row)
        else:
            if any(row[k] < previous[k] for k in (*COUNTERS, *PEAKS)):
                raise ValueError(f"round {number}: a cumulative reading decreased")
            if not row["frames"] >= row["over_16"] >= row["over_33"] >= row["over_50"] >= 0:
                raise ValueError(f"round {number}: inconsistent slow frame counts")
            if any(row[k] > row[peak] for k, peak in READINGS):
                raise ValueError(f"round {number}: reading above its peak")
            first_memory = first_memory or row["memory_kib"]
        # Progress reports are cumulative. Count a round only at its last sample.
        if event in ("result", "complete"):
            elapsed += row["time_ms"]
            ends.append(row)
        previous = row
    if not ends or ends[-1]["event"] != "complete" or elapsed < DURATION_MS:
        raise ValueError("missing complete record or less than 20 minutes of active flight")
    last = ends[-1]
    totals = {k: sum(r[k] for r in ends) for k in COUNTERS}
    peaks = {k: max(r[k] for r in ends) for k in PEAKS}
    if not totals["frames"] or not totals["sticks"]:
        raise ValueError("missing frame or joystick samples")
    if last["duo"] and min(peaks["rx_peak"], peaks["tx_peak"]) < 0:
        raise ValueError("missing Bluetooth queue readings")
    return dict(totals, **peaks, duo=last["duo"], host=last["host"], rounds=len(ends),
                fps=round(totals["frames"] * 1000 / elapsed, 2),
                stick_p95_ms=[r["stick_p95_ms"] for r in ends],
                frame_p95_ms=[r["p95_ms"] for r in ends],
                memory_kib=[first_memory, last["memory_kib"]], pss=last["pss"],
                results=[(r["level"], r["score"]) for r in ends[:-1]],
                last_progress=(last["level"], last["score"]))


def compare(first, second):
    if not first["duo"] or not second["duo"] or first["host"] == second["host"]:
        raise ValueError("expected one host and one guest")
    # A player can reach the time limit while the other device is still playing.
    shared = min(len(first["results"]), len(second["results"]))
    for i in range(shared):
        if first["results"][i] != second["results"][i]:
            raise ValueError(f"round {i + 1}: settled levels or scores differ")
    return shared


def load_report(path):
    try:
        with path.open(encoding="utf-8") as log:
            return summarize(log)
    except (KeyError, TypeError, ValueError) as exc:
        raise ValueError(f"{path.name}: {exc}") from exc


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("flight", type=Path)
    parser.add_argument("partner", nargs="?", type=Path)
    args = parser.parse_args()
    try:
        reports = [load_report(path) for path in (args.flight, args.partner) if path]
        result = {"flights": reports}
        if args.partner:
            result["settled_rounds_compared"] = compare(*reports)
        elif reports[0]["duo"]:
            raise ValueError("a second log is required for co-op")
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
