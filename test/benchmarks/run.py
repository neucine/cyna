#!/usr/bin/env python3
"""Build, validate, and time paired Cyna/Rust programs or two build variants."""

import argparse
import hashlib
import json
import platform
import random
import re
import shutil
import statistics
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parent
TIME_BIN = Path("/usr/bin/time")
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


def parse_peak_rss(stderr, system):
    if system == "Darwin":
        match = re.search(r"(\d+)\s+maximum resident set size", stderr)
        if match is None:
            match = re.search(r"(\d+)\s+peak memory footprint", stderr)
        return int(match.group(1)) if match else None
    match = re.search(r"Maximum resident set size \(kbytes\):\s*(\d+)", stderr)
    return int(match.group(1)) * 1024 if match else None


def measure(args, *, cwd=None, timeout=120):
    """Run one command, returning stdout, wall seconds, and peak RSS bytes."""
    system = platform.system()
    wrapper = []
    if TIME_BIN.exists():
        if system == "Darwin":
            wrapper = [str(TIME_BIN), "-l"]
        elif system == "Linux":
            wrapper = [str(TIME_BIN), "-v"]
    start = time.perf_counter_ns()
    result = subprocess.run(wrapper + [str(arg) for arg in args], cwd=cwd,
                            text=True, capture_output=True, timeout=timeout)
    seconds = (time.perf_counter_ns() - start) / 1_000_000_000
    if result.returncode:
        raise RuntimeError(f"command failed ({result.returncode}): {args!r}\n"
                           f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}")
    return result.stdout, seconds, parse_peak_rss(result.stderr, system)


def cold_clean(project, extras):
    for root in [project, *extras]:
        shutil.rmtree(root / ".cyna-cache", ignore_errors=True)
        shutil.rmtree(root / "build", ignore_errors=True)


def median_or_none(values):
    present = [value for value in values if value is not None]
    return statistics.median(present) if present else None


def summarize(values):
    present = [value for value in values if value is not None]
    if not present:
        return {"median": None, "min": None, "max": None}
    return {"median": statistics.median(present), "min": min(present),
            "max": max(present)}


def compare_variants(options, report, build_dir):
    report["settings"].update({
        "compare_builds": options.compare_builds,
        "compare_incremental_builds": options.compare_incremental_builds,
        "compare_touch": options.compare_touch,
        "compare_clean_extra": [str(path) for path in options.compare_clean_extra],
        "timing": "alternating whole-process runs with wall clock and peak RSS",
    })
    variants = {
        "a": {"label": options.compare_label_a,
              "project": str(options.compare_project_a.resolve()),
              "build_args": options.compare_build_arg_a,
              "build_seconds": [], "binary_bytes": [], "run_seconds": [],
              "peak_rss_bytes": [], "incremental_build_seconds": []},
        "b": {"label": options.compare_label_b,
              "project": str(options.compare_project_b.resolve()),
              "build_args": options.compare_build_arg_b,
              "build_seconds": [], "binary_bytes": [], "run_seconds": [],
              "peak_rss_bytes": [], "incremental_build_seconds": []},
    }
    extras = [path.resolve() for path in options.compare_clean_extra]
    binaries = {}

    for iteration in range(options.compare_builds):
        order = ["a", "b"] if iteration % 2 == 0 else ["b", "a"]
        for key in order:
            variant = variants[key]
            cold_clean(Path(variant["project"]), extras)
            binary = build_dir / f"{variant['label']}-{iteration}"
            build = [options.cyna, "build", str(variant["project"]),
                     "--output", str(binary), *variant["build_args"]]
            _, seconds, _ = measure(build, timeout=1800)
            variant["build_seconds"].append(seconds)
            variant["binary_bytes"].append(binary.stat().st_size)
            binaries[key] = binary
            print(f"{variant['label']}: cold build {seconds:.2f}s, "
                  f"{binary.stat().st_size} bytes")

    if options.compare_touch:
        for iteration in range(options.compare_incremental_builds):
            order = ["a", "b"] if iteration % 2 == 0 else ["b", "a"]
            for key in order:
                variant = variants[key]
                binary = binaries[key]
                touched = []
                try:
                    for relative in options.compare_touch:
                        path = Path(variant["project"]) / relative
                        original = path.read_bytes()
                        touched.append((path, original))
                        suffix = f"\n// ab incremental {variant['label']} {iteration}\n"
                        path.write_bytes(original + suffix.encode())
                    build = [options.cyna, "build", str(variant["project"]),
                             "--output", str(binary), *variant["build_args"]]
                    _, seconds, _ = measure(build, timeout=1800)
                    variant["incremental_build_seconds"].append(seconds)
                    print(f"{variant['label']}: incremental build {seconds:.2f}s")
                finally:
                    for path, original in touched:
                        path.write_bytes(original)

    actual = {key: command([str(binary)], cwd=variants[key]["project"]).stdout
              for key, binary in binaries.items()}
    if actual["a"] != actual["b"]:
        raise SystemExit(f"output mismatch: {actual!r}")
    if options.expected_stdout is not None:
        if actual["a"] != options.expected_stdout:
            raise SystemExit(f"unexpected result: {actual['a']!r}")

    for index in range(options.warmups):
        for key in (["a", "b"] if index % 2 == 0 else ["b", "a"]):
            measure([binaries[key]], cwd=variants[key]["project"], timeout=120)

    for index in range(options.repetitions):
        for key in (["a", "b"] if index % 2 == 0 else ["b", "a"]):
            stdout, seconds, peak_rss = measure(
                [binaries[key]], cwd=variants[key]["project"], timeout=120)
            if stdout != actual[key]:
                raise SystemExit("output changed during timing")
            variants[key]["run_seconds"].append(seconds)
            variants[key]["peak_rss_bytes"].append(peak_rss)

    for key, variant in variants.items():
        variant["build_seconds_summary"] = summarize(variant["build_seconds"])
        variant["incremental_build_seconds_summary"] = summarize(
            variant["incremental_build_seconds"])
        variant["binary_bytes_summary"] = summarize(variant["binary_bytes"])
        variant["run_seconds_summary"] = summarize(variant["run_seconds"])
        variant["peak_rss_bytes_summary"] = summarize(variant["peak_rss_bytes"])
    report["mode"] = "compare"
    report["variants"] = variants
    report["comparison"] = {
        "run_ratio_a_over_b": (variants["a"]["run_seconds_summary"]["median"] /
                               variants["b"]["run_seconds_summary"]["median"]),
        "build_ratio_a_over_b": (variants["a"]["build_seconds_summary"]["median"] /
                                 variants["b"]["build_seconds_summary"]["median"]),
        "incremental_ratio_a_over_b": (
            variants["a"]["incremental_build_seconds_summary"]["median"] /
            variants["b"]["incremental_build_seconds_summary"]["median"]
            if variants["a"]["incremental_build_seconds_summary"]["median"] is not None
            and variants["b"]["incremental_build_seconds_summary"]["median"] is not None
            else None),
        "binary_ratio_a_over_b": (variants["a"]["binary_bytes_summary"]["median"] /
                                  variants["b"]["binary_bytes_summary"]["median"]),
    }
    for key in ("a", "b"):
        variant = variants[key]
        peak = variant["peak_rss_bytes_summary"]["median"]
        incremental = variant["incremental_build_seconds_summary"]["median"]
        peak_text = f", peak {peak / 1_000_000:.2f} MB" if peak is not None else ""
        incremental_text = f", incremental {incremental:.2f}s" if incremental is not None else ""
        print(f"{variant['label']}: build {variant['build_seconds_summary']['median']:.2f}s"
              f"{incremental_text}, "
              f"{variant['binary_bytes_summary']['median'] / 1_000_000:.2f} MB, "
              f"run {variant['run_seconds_summary']['median']:.4f}s{peak_text}")
    comparison = report["comparison"]
    incremental_ratio = comparison["incremental_ratio_a_over_b"]
    incremental_text = (f", incremental {incremental_ratio:.2f}x"
                        if incremental_ratio is not None else "")
    print(f"{variants['a']['label']} over {variants['b']['label']}: "
          f"build {comparison['build_ratio_a_over_b']:.2f}x{incremental_text}, "
          f"binary {comparison['binary_ratio_a_over_b']:.2f}x, "
          f"run {comparison['run_ratio_a_over_b']:.2f}x")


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
    parser.add_argument("--compare-project-a", type=Path,
                        help="Project directory for A/B variant A")
    parser.add_argument("--compare-project-b", type=Path,
                        help="Project directory for A/B variant B")
    parser.add_argument("--compare-label-a", default="A")
    parser.add_argument("--compare-label-b", default="B")
    parser.add_argument("--compare-build-arg-a", action="append", default=[],
                        help="Extra cyna build argument for variant A; repeatable")
    parser.add_argument("--compare-build-arg-b", action="append", default=[],
                        help="Extra cyna build argument for variant B; repeatable")
    parser.add_argument("--compare-clean-extra", type=Path, action="append",
                        default=[], help="Extra dependency root to clean; repeatable")
    parser.add_argument("--compare-builds", type=int, default=3,
                        help="Cold build samples per variant")
    parser.add_argument("--compare-incremental-builds", type=int, default=2,
                        help="Incremental build samples per variant")
    parser.add_argument("--compare-touch", action="append", default=[],
                        help="Project-relative source file to touch for incremental builds")
    parser.add_argument("--expected-stdout", help="Expected program stdout for compare mode")
    options = parser.parse_args()
    if options.repetitions < 3 or options.warmups < 0:
        parser.error("repetitions must be at least 3 and warmups nonnegative")
    if (options.compare_project_a is None) != (options.compare_project_b is None):
        parser.error("compare mode needs both --compare-project-a and --compare-project-b")
    if options.compare_builds < 1:
        parser.error("compare-builds must be positive")
    if options.compare_incremental_builds < 1:
        parser.error("compare-incremental-builds must be positive")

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

    if options.compare_project_a is not None:
        report["cases"] = None
        compare_variants(options, report, build_dir)
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps(report, indent=2) + "\n")
        print(f"Raw results: {output}")
        return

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
        peak_rss_samples = {"cyna": [], "rust": []}
        for _ in range(options.repetitions):
            order = ["cyna", "rust"]
            rng.shuffle(order)
            for language in order:
                stdout, seconds, peak_rss = measure([str(binaries[language])],
                                                    cwd=ROOT, timeout=120)
                if stdout != actual[language]:
                    raise SystemExit(f"{name}: output changed during timing")
                samples[language].append(seconds)
                peak_rss_samples[language].append(peak_rss)

        medians = {language: statistics.median(values)
                   for language, values in samples.items()}
        report["cases"][name] = {
            "source_sha256": {language: hashlib.sha256(
                (directory / ("main.cy" if language == "cyna" else "main.rs"))
                .read_bytes()).hexdigest() for language in binaries},
            "build_commands": builds,
            "build_seconds": build_seconds,
            "binary_bytes": {language: binary.stat().st_size
                             for language, binary in binaries.items()},
            "expected_stdout": actual["cyna"],
            "run_seconds": samples,
            "run_peak_rss_bytes": peak_rss_samples,
            "median_seconds": medians,
            "median_peak_rss_bytes": {language: median_or_none(values)
                                      for language, values in peak_rss_samples.items()},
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
