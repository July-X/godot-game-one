"""Exercise route 07 over a real local link. Require identical reports on both screens."""
import argparse
import json
import time
from pathlib import Path

from run_dual_intercept_probe import run_pair

CASES = ("split", "swap", "late", "group", "bypass", "timeout", "downed", "wipe", "retry",
         "rejoin-aim", "rejoin-flight", "rejoin-pickup", "rejoin-result", "exit", "link-timeout",
         "wrong-mode", "wrong-dual", "unseen", "rescue-aim", "rescue-flight", "rush",
         "timeout-locked", "timeout-left", "timeout-right", "timeout-cover", "timeout-retry",
         "leave-host", "leave-guest", "retry-in-flight", "leave-pressed")


def reviews(path):
    prefix = "[ESCORT] RESULT "
    log = path.read_text(encoding="utf-8")
    return [json.loads(row[len(prefix):]) for row in log.splitlines() if row.startswith(prefix)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--case", choices=CASES, action="append")
    parser.add_argument("--capture", action="store_true")
    parser.add_argument("--radio", action="store_true", help="use the Bluetooth peer and loopback radio stream")
    parser.add_argument("--tablet-first", action="store_true")
    args = parser.parse_args()
    results = []
    for index, mode in enumerate(args.case or CASES):
        wide_host = (index % 2 == 0) != args.tablet_first
        folder = args.destination / mode
        barrier = folder.resolve() / f"observed-{time.monotonic_ns()}"
        passed = run_pair(args.destination, mode, wide_host, args.capture,
                          probe="escort", marker="ESCORT", extra_args=(str(barrier), "radio" if args.radio else "enet"))
        if passed:
            host, guest = (reviews(folder / f"{role}.log") for role in ("host", "client"))
            expected = {"retry": 2, "timeout-retry": 3}.get(mode, 1)
            if mode.startswith("wrong-") or mode in ("exit", "link-timeout"):
                expected = 0
            passed = host == guest and len(host) == expected
        results.append({"case": mode, "host": "20:9" if wide_host else "4:3", "radio": args.radio,
                        "passed": passed, "results": host if passed else []})
        print(json.dumps(results[-1], ensure_ascii=False), flush=True)
    (args.destination / "results.json").write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
    return int(not all(row["passed"] for row in results))


if __name__ == "__main__":
    raise SystemExit(main())
