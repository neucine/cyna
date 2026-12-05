#!/usr/bin/env python3
"""Build, validate, and repeatedly time paired Cyna/Rust programs."""

import argparse
import hashlib
import json
import platform
import random
import statistics
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parent
CASES = {
    "integer_hash": {
        "directory": ROOT / "integer_hash",
        "expected": "2901053953\n",
    },
    "integer_parse": {
        "directory": ROOT / "integer_parse",
        "expected": "999999000000\n",
    },
    "vector_growth": {
        "directory": ROOT / "vector_growth",
        "expected": "6444823112819296\n",
    },
}


def command(args, *, cwd=None, timeout=120, include_stderr=False):
    result = subprocess.run(args, cwd=cwd, text=True, capture_output=True,
                            timeout=timeout)
    if result.returncode:
        raise RuntimeError(f"command failed ({result.returncode}): {args!r}\n"
                           f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}")
    if include_stderr:
        result.stdout += result.stderr
    return result


def timed(args, *, cwd=None, timeout=120):
    start = time.perf_counter_ns()
    result = command(args, cwd=cwd, timeout=timeout)
    return result, (time.perf_counter_ns() - start) / 1_000_000_000


def write_integer_input(path):
    digest = hashlib.sha256()
    with path.open("wb") as output:
        for index in range(2_000_000):
            line = f"{(index * 73) % 1_000_000}\n".encode("ascii")
            output.write(line)
            digest.update(line)
    return digest.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repetitions", type=int, default=15)
    parser.add_argument("--warmups", type=int, default=3)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--cyna", default="cyna", help="Cyna compiler executable")
    parser.add_argument("--case", choices=CASES, action="append",
                        help="Run only this case; repeat to select several")
    parser.add_argument("--output", type=Path, default=ROOT / "results" / "local.json")
    options = parser.parse_args()
    if options.repetitions < 3 or options.warmups < 0:
        parser.error("repetitions must be at least 3 and warmups nonnegative")

    output = options.output.resolve()
    build_dir = ROOT / "build"
    build_dir.mkdir(exist_ok=True)
    input_sha256 = write_integer_input(build_dir / "integers.txt")
    report = {
        "schema": 1,
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "host": {"system": platform.system(), "release": platform.release(),
                 "machine": platform.machine(), "processor": platform.processor()},
        "tools": {
            "cyna": command([options.cyna, "version", "--verbose"],
                            include_stderr=True).stdout.strip(),
            "rustc": command(["rustc", "--version", "--verbose"]).stdout.strip(),
        },
        "source_revision": command(["git", "rev-parse", "HEAD"], cwd=ROOT).stdout.strip(),
        "source_status": command(["git", "status", "--short", "--", "test/benchmarks"],
                                 cwd=ROOT).stdout.strip(),
        "settings": {"repetitions": options.repetitions, "warmups": options.warmups,
                     "seed": options.seed, "timing": "wall clock per fresh process"},
        "inputs": {"integers.txt": {"generation": "2,000,000 lines: (index * 73) % 1,000,000",
                                    "sha256": input_sha256}},
        "cases": {},
    }
    rng = random.Random(options.seed)

    selected = options.case or list(CASES)
    for name in selected:
        case = CASES[name]
        directory = case["directory"]
        binaries = {language: build_dir / f"{name}-{language}"
                    for language in ("cyna", "rust")}
        builds = {
            "cyna": [options.cyna, "build", str(directory), "--output", str(binaries["cyna"])],
            "rust": ["rustc", str(directory / "main.rs"), "-C", "opt-level=3",
                     "-C", "codegen-units=1", "-o", str(binaries["rust"])],
        }
        build_seconds = {}
        for language in ("cyna", "rust"):
            _, build_seconds[language] = timed(builds[language], timeout=600)

        actual = {language: command([str(binary)], cwd=ROOT, timeout=120).stdout
                  for language, binary in binaries.items()}
        if actual["cyna"] != actual["rust"]:
            raise SystemExit(f"{name}: output mismatch: {actual!r}")
        if case["expected"] and actual["cyna"] != case["expected"]:
            raise SystemExit(f"{name}: unexpected result: {actual['cyna']!r}")

        for _ in range(options.warmups):
            for binary in binaries.values():
                command([str(binary)], cwd=ROOT, timeout=120)

        samples = {"cyna": [], "rust": []}
        for _ in range(options.repetitions):
            order = ["cyna", "rust"]
            rng.shuffle(order)
            for language in order:
                result, seconds = timed([str(binaries[language])], cwd=ROOT, timeout=120)
                if result.stdout != actual[language]:
                    raise SystemExit(f"{name}: output changed during timing")
                samples[language].append(seconds)

        medians = {language: statistics.median(values)
                   for language, values in samples.items()}
        report["cases"][name] = {
            "source_sha256": {language: hashlib.sha256(
                (directory / ("main.cy" if language == "cyna" else "main.rs"))
                .read_bytes()).hexdigest() for language in binaries},
            "build_commands": builds,
            "build_seconds": build_seconds,
            "expected_stdout": actual["cyna"],
            "run_seconds": samples,
            "median_seconds": medians,
            "range_seconds": {language: [min(values), max(values)]
                              for language, values in samples.items()},
            "ratio_cyna_over_rust": medians["cyna"] / medians["rust"],
        }
        print(f"{name}: Cyna {medians['cyna']:.4f}s, Rust {medians['rust']:.4f}s "
              f"({medians['cyna'] / medians['rust']:.2f}x)")

    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2) + "\n")
    print(f"Raw results: {output}")


if __name__ == "__main__":
    main()
