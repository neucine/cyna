#!/usr/bin/env python3
"""Compare same-host Cyna feature results from two JSON runs."""

import argparse
import json
from pathlib import Path


def read_report(path):
    report = json.loads(path.read_text())
    if report.get("lane") != "in-process feature timing":
        raise ValueError(f"{path}: wrong timing lane")
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    options = parser.parse_args()
    baseline = read_report(options.baseline)
    candidate = read_report(options.candidate)
    for field in ("system", "machine"):
        if baseline["host"][field] != candidate["host"][field]:
            parser.error(f"host {field} differs")
    names = sorted(baseline["cases"].keys() & candidate["cases"].keys())
    if not names:
        parser.error("no shared cases")
    print("Cyna in-process feature timing; use results from the same host")
    print("Negative change means faster; changes above 10% need an idle-host repeat")
    for name in names:
        before, after = baseline["cases"][name], candidate["cases"][name]
        if before["operations_per_batch"] != after["operations_per_batch"]:
            parser.error(f"{name}: different work per batch")
        if before["source_sha256"] != after["source_sha256"]:
            parser.error(f"{name}: benchmark source changed")
        earlier = before["median_nanoseconds_per_operation"]["cyna"]
        later = after["median_nanoseconds_per_operation"]["cyna"]
        change = (later / earlier - 1) * 100
        flag = " repeat" if abs(change) > 10 else ""
        print(f"{name}: {earlier:.3f} -> {later:.3f} ns/op "
              f"({change:+.1f}%){flag}")


if __name__ == "__main__":
    main()
