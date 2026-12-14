#!/usr/bin/env python3
"""Run paired in-process feature timings, separate from whole-process timings."""

import argparse
import hashlib
import json
import os
import platform
import random
import statistics
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

from run import write_integer_input


ROOT = Path(__file__).resolve().parent
CASES = {
    "integer_hash": {"operations": 120_000_000, "checksum": 1_337_463_809,
                     "feature": "wrapping arithmetic and loop"},
    "checked_arithmetic": {"operations": 120_000_000, "checksum": 165_024,
                           "feature": "checked arithmetic",
                           "note": "Rust control uses rustc LLVM 23.1.1, whose "
                                   "division-by-constant expansion is shorter "
                                   "than the bundled clang 22.1.8; a C control "
                                   "built with the same clang matches Cyna, and "
                                   "a staged LLVM 23.1.7 bundle matches Rust"},
    "branch_call": {"operations": 240_000_000, "checksum": 4_900,
                    "feature": "branch, call, and loop"},
    "bounds_scan": {"operations": 1_200_000_000, "checksum": 2_785_203_201,
                    "feature": "fixed array indexing and bounds"},
    "result_narrowing": {"operations": 120_000_000, "checksum": 1_337_463_809,
                         "feature": "result success narrowing"},
    "list_lifecycle": {"operations": 325_000_000, "checksum": 4_293_193_057,
                       "feature": "List/Vec growth, traversal, and cleanup",
                       "operation_unit": "one push and one read; allocation amortized"},
    "dense_lifecycle": {"operations": 325_000_000, "checksum": 4_293_193_057,
                        "feature": "dense/Vec growth, traversal, and cleanup",
                        "operation_unit": "one push and one read; allocation amortized"},
    "cast_narrowing": {"operations": 120_000_000, "checksum": 1_303_646_849,
                       "feature": "checked integer narrowing and optional branch"},
    "dense_clone": {"operations": 5_000_000, "checksum": 3_130_000_225,
                    "feature": "explicit dense/Vec clone and cleanup"},
    "generic_arithmetic": {"operations": 120_000_000, "checksum": 1_337_463_809,
                           "feature": "monomorphized generic arithmetic"},
    "switch_dispatch": {"operations": 120_000_000, "checksum": 2_037_763_841,
                        "feature": "switch dispatch and function call"},
    "defer_scope": {"operations": 120_000_000, "checksum": 1_009_345_792,
                    "feature": "scope-exit callback via defer/Drop"},
    "dense_view_scan": {"operations": 1_200_000_000, "checksum": 2_785_203_201,
                        "feature": "dense slice view and indexed scan"},
    "nested_owned_cleanup": {"operations": 5_000_000, "checksum": 3_130_000_225,
                             "feature": "clone and release dense storage in an owned struct"},
    "clone_handoff": {"operations": 5_000_000, "checksum": 3_130_000_225,
                      "feature": "clone, owned argument/return handoff, and release"},
    "dense_reserved": {"operations": 325_000_000, "checksum": 4_293_193_057,
                       "feature": "reserved dense growth, traversal, and cleanup",
                       "operation_unit": "one push and one read; allocation amortized"},
    "optional_flow": {"operations": 120_000_000, "checksum": 613_646_849,
                      "feature": "optional construction and success/none narrowing"},
    "struct_state": {"operations": 120_000_000, "checksum": 3_351_937_263,
                     "feature": "struct field updates and value return"},
    "float_reduction": {"operations": 240_000_000, "checksum": 4_207_305_985,
                        "feature": "exact f64 conversion and reduction"},
    "map_lookup": {"operations": 800_000, "checksum": 1_062_030_209,
                   "feature": "public Map/HashMap integer-key lookup",
                   "layer": "standard library", "default": False,
                   "parity_eligible": False},
    "map_linear_control": {"operations": 800_000,
                           "checksum": 1_062_030_209,
                           "feature": "public Map versus Rust linear Vec lookup",
                           "layer": "standard library", "default": False},
    "dense_linear_lookup": {"operations": 800_000,
                            "checksum": 1_062_030_209,
                            "feature": "dense entry linear scan versus Rust Vec",
                            "layer": "language storage control", "default": False},
    "c_abi_call": {"operations": 180_000_000,
                   "checksum": 4_207_305_985,
                   "feature": "observable call through the C ABI",
                   "layer": "C interop",
                   "operation_unit": "one call to the shared C shim"},
    "c_abi_callback": {"operations": 120_000_000,
                       "checksum": 2_827_305_985,
                       "feature": "C callback into exported language function",
                       "layer": "C interop",
                       "operation_unit": "one C call and callback"},
    "c_owned_roundtrip": {"operations": 8_000_000,
                          "checksum": 2_052_469_505,
                          "feature": "C-owned raw handle allocation and consumption",
                          "layer": "C interop",
                          "operation_unit": "one C allocation and free round trip"},
    "integer_parse_core": {"operations": 64_000_000,
                           "checksum": 31_999_968_000_136,
                           "feature": "decimal parsing with branches and checked byte access",
                           "layer": "composed language core",
                           "operation_unit": "one decimal line parsed"},
    "protocol_dispatch": {"operations": 120_000_000,
                          "checksum": 1_337_463_809,
                          "feature": "specialized protocol method dispatch"},
    "string_clone": {"operations": 6_000_000, "checksum": 766_779_097,
                     "feature": "owned string clone, byte read, and cleanup",
                     "layer": "standard library"},
}
WARMUP_BATCHES = 3
TIMED_BATCHES = 20
INITIAL_SEED = 0x04030201
MODULUS = 1 << 32
MIN_MEDIAN_BATCH_NS = 100_000_000
LIFECYCLE_CASES = {"list_lifecycle", "dense_lifecycle", "dense_reserved"}


def large_source(directory, output, case):
    output.mkdir(parents=True, exist_ok=True)
    (output / "cyna.toml").write_bytes((directory / "cyna.toml").read_bytes())
    if (directory / "shim.c").exists():
        (output / "shim.c").write_bytes((directory / "shim.c").read_bytes())
    if case["name"] == "integer_parse_core":
        for filename, old, new in (("main.cy", "while pass < 32", "while pass < 64"),
                                   ("main.rs", "0..32u32", "0..64u32")):
            source = (directory / filename).read_text()
            if source.count(old) != 1:
                raise RuntimeError(f"{case['name']}/{filename}: expected one pass limit")
            (output / filename).write_text(source.replace(old, new))
        return output
    count = 3250 if case["name"] in LIFECYCLE_CASES else case["operations"]
    old_cyna, new_cyna = str(count), str(count * 2)
    old_rust, new_rust = ((str(count), str(count * 2))
                          if case["name"] in LIFECYCLE_CASES else
                          (f"{count:_}", f"{count * 2:_}"))
    for filename, old, new in (("main.cy", old_cyna, new_cyna),
                               ("main.rs", old_rust, new_rust)):
        source = (directory / filename).read_text()
        if source.count(old) != 1:
            raise RuntimeError(f"{case['name']}/{filename}: expected one workload limit {old}")
        (output / filename).write_text(source.replace(old, new))
    return output


def command(args, *, timeout=600, include_stderr=False, env=None):
    result = subprocess.run(args, cwd=ROOT, text=True, capture_output=True,
                            timeout=timeout, env=env)
    if result.returncode:
        raise RuntimeError(f"command failed ({result.returncode}): {args!r}\n"
                           f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}")
    return result.stdout + result.stderr if include_stderr else result.stdout


ALLOC_STATS_PREFIX = "cyna-alloc-stats "


def parse_alloc_stats(text):
    for line in reversed(text.splitlines()):
        if not line.startswith(ALLOC_STATS_PREFIX):
            continue
        stats = {}
        for field in line[len(ALLOC_STATS_PREFIX):].split():
            key, _, value = field.partition("=")
            if not value:
                continue
            stats[key] = int(value)
        if "allocations" not in stats:
            raise RuntimeError(f"malformed allocation stats line: {line!r}")
        return stats
    return None


def result_metric(case_result):
    medians = case_result.get("median_nanoseconds_per_operation") or {}
    for key in ("a", "cyna"):
        if key in medians:
            return key, medians[key]
    for key, value in medians.items():
        return key, value
    return None, None


def expected_checksum(steps):
    # Compose affine transforms x -> multiplier*x + increment modulo 2^32.
    multiplier, increment = 1_664_525, 1_013_904_223
    result_multiplier, result_increment = 1, 0
    while steps:
        if steps & 1:
            result_multiplier = result_multiplier * multiplier % MODULUS
            result_increment = (result_increment * multiplier + increment) % MODULUS
        increment = increment * (multiplier + 1) % MODULUS
        multiplier = multiplier * multiplier % MODULUS
        steps >>= 1
    return (result_multiplier * INITIAL_SEED + result_increment) % MODULUS


def affine_checksum(start, multiplier, increment, steps, modulus=MODULUS):
    result_multiplier, result_increment = 1, 0
    while steps:
        if steps & 1:
            result_multiplier = result_multiplier * multiplier % modulus
            result_increment = (result_increment * multiplier + increment) % modulus
        increment = increment * (multiplier + 1) % modulus
        multiplier = multiplier * multiplier % modulus
        steps >>= 1
    return (result_multiplier * start + result_increment) % modulus


def matrix_product(left, right):
    return [[sum(left[row][middle] * right[middle][column]
                 for middle in range(3)) % MODULUS
             for column in range(3)] for row in range(3)]


def struct_checksum(operations):
    matrix = [[1_664_525, 1, 0], [0, 1, 17], [0, 0, 1]]
    power = [[int(row == column) for column in range(3)] for row in range(3)]
    while operations:
        if operations & 1:
            power = matrix_product(power, matrix)
        matrix = matrix_product(matrix, matrix)
        operations >>= 1
    multiplier = sum(power[row][column]
                     for row in (0, 1) for column in (0, 1)) % MODULUS
    increment = (17 * (power[0][1] + power[1][1]) +
                 power[0][2] + power[1][2]) % MODULUS
    return affine_checksum(INITIAL_SEED, multiplier, increment,
                           WARMUP_BATCHES + TIMED_BATCHES)


def independent_checksum(name, operations):
    batches = WARMUP_BATCHES + TIMED_BATCHES
    if name in ("integer_hash", "result_narrowing", "generic_arithmetic",
                "protocol_dispatch"):
        return expected_checksum(batches * operations)
    if name == "checked_arithmetic":
        return (INITIAL_SEED % 1_000_003 + 17 * batches * operations) % 1_000_003
    if name in ("bounds_scan", "dense_view_scan"):
        full_cycles, tail = divmod(operations, 1024)
        index_sum = full_cycles * (1023 * 1024 // 2) + tail * (tail - 1) // 2
        return affine_checksum(INITIAL_SEED, operations + 1,
                               1_664_525 * index_sum, batches)
    if name in ("map_lookup", "map_linear_control", "dense_linear_lookup"):
        full_cycles, tail = divmod(operations, 1024)
        index_sum = full_cycles * (1023 * 1024 // 2) + tail * (tail - 1) // 2
        return affine_checksum(INITIAL_SEED, operations + 1,
                               17 * index_sum, batches)
    if name == "integer_parse_core":
        passes = operations // 2_000_000
        digit_sum = (passes // 10) * 45 + sum(range(passes % 10))
        return passes * 999_999_000_000 + digit_sum
    if name == "string_clone":
        return (INITIAL_SEED + batches * (operations // 32) * 3150) % MODULUS
    if name in ("c_abi_call", "c_abi_callback"):
        return (INITIAL_SEED + batches * operations) % MODULUS
    if name == "c_owned_roundtrip":
        cycles, tail = divmod(operations, 256)
        contribution = cycles * (255 * 256 // 2) + tail * (tail - 1) // 2
        return (INITIAL_SEED + batches * contribution) % MODULUS
    if name == "switch_dispatch":
        return (INITIAL_SEED + batches * (operations // 4) * 90) % MODULUS
    if name == "optional_flow":
        cycle_sum = 128 * 127 + 128
        return (INITIAL_SEED + batches * (operations // 256) * cycle_sum) % MODULUS
    if name == "struct_state":
        return struct_checksum(operations)
    if name == "float_reduction":
        return (INITIAL_SEED + batches * operations * 3 // 4) % MODULUS
    if name == "defer_scope":
        multiplier = pow(1_664_525, operations, MODULUS)
        final = expected_checksum(operations)
        increment = (final - multiplier * INITIAL_SEED) % MODULUS
        return affine_checksum(INITIAL_SEED, multiplier + 1,
                               increment + (operations // 4) * 6, batches)
    if name in LIFECYCLE_CASES:
        items = 100_000
        return affine_checksum(INITIAL_SEED, items + 1,
                               items * (items - 1) // 2,
                               batches * (operations // items))
    if name in ("dense_clone", "nested_owned_cleanup", "clone_handoff"):
        count, width = operations, 128
        full_cycles, tail = divmod(count, width)
        index_sum = full_cycles * (width - 1) * width // 2 + tail * (tail - 1) // 2
        return affine_checksum(INITIAL_SEED, count + 1, index_sum, batches)
    if name == "cast_narrowing":
        value = INITIAL_SEED
        full_cycles, tail = divmod(operations, 512)
        for _ in range(batches):
            low = value % 512
            contribution = full_cycles * (255 * 256 // 2 + 256)
            for _ in range(tail):
                low = (low * 1_664_525 + 1_013_904_223) % 512
                contribution += low if low < 256 else 1
            value = (value + contribution) % MODULUS
        return value
    if name == "branch_call":
        value = INITIAL_SEED
        seen = {}
        total = batches * operations
        step = 0
        while step < total:
            previous = seen.get(value)
            if previous is not None:
                remaining = (total - step) % (step - previous)
                total = step + remaining
                seen.clear()
            else:
                seen[value] = step
            value = value // 2 + 101 if value % 2 == 0 else (value * 3 + 1) % MODULUS
            step += 1
        return value
    raise ValueError(name)


def read_samples(binary, expected):
    lines = command([str(binary)]).splitlines()
    if len(lines) != TIMED_BATCHES + 1:
        raise RuntimeError(f"{binary}: expected {TIMED_BATCHES + 1} lines, got {len(lines)}")
    try:
        values = [int(line) for line in lines]
    except ValueError as error:
        raise RuntimeError(f"{binary}: noninteger output") from error
    if any(value <= 0 for value in values[:-1]) or values[-1] != expected:
        raise RuntimeError(f"{binary}: invalid timings or checksum: {values!r}")
    return values[:-1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sessions", type=int, default=3)
    parser.add_argument("--seed", type=int, default=1, help="process-order random seed")
    parser.add_argument("--size", choices=("small", "large"), default="small",
                        help="large doubles the timed work in each batch")
    parser.add_argument("--cyna", default="cyna")
    parser.add_argument("--build-arg", action="append", default=[],
                        help="Extra argument passed to every cyna build; repeat as needed")
    parser.add_argument("--alloc-stats", action="store_true",
                        help="After timing, run the Cyna binary once with "
                             "CYNA_ALLOC_STATS=1 and record allocation counts")
    parser.add_argument("--compare-cyna",
                        help="Second compiler for an alternating A/B run")
    parser.add_argument("--compare-build-arg", action="append", default=[],
                        help="Build argument for the B compiler; repeat as needed")
    parser.add_argument("--label-a", default="A", help="Name for the A variant")
    parser.add_argument("--label-b", default="B", help="Name for the B variant")
    parser.add_argument("--case", choices=CASES, action="append",
                        help="Run only selected cases; repeat for several")
    parser.add_argument("--baseline", type=Path,
                        help="Earlier --output JSON to compare against the current run")
    parser.add_argument("--output", type=Path,
                        default=ROOT / "results" / "feature-local.json")
    options = parser.parse_args()
    if options.sessions < 3:
        parser.error("sessions must be at least 3")

    command([sys.executable, str(ROOT / "run_correctness.py"),
             "--cyna", options.cyna])

    compare_mode = options.compare_cyna is not None or bool(options.compare_build_arg)
    languages = ("a", "b") if compare_mode else ("cyna", "rust")
    selected = options.case or [name for name, case in CASES.items()
                                if case.get("default", True)]
    build_dir = ROOT / "build"
    build_dir.mkdir(exist_ok=True)
    integer_input_sha256 = (write_integer_input(build_dir / "integers.txt")
                            if "integer_parse_core" in selected else None)
    seed_file = build_dir / "feature-seed.bin"
    seed_file.write_bytes(INITIAL_SEED.to_bytes(4, "little"))
    results = {}
    rng = random.Random(options.seed)
    for name in selected:
        case = {**CASES[name], "name": name}
        canonical_directory = ROOT / "feature" / name
        directory = (canonical_directory if options.size == "small" else
                     large_source(canonical_directory,
                                  build_dir / "large-source" / name, case))
        operations = case["operations"] * (2 if options.size == "large" else 1)
        binaries = {language: build_dir / f"feature-{name}-{options.size}-{language}"
                    for language in languages}
        if compare_mode:
            b_compiler = options.compare_cyna or options.cyna
            builds = {
                "a": [options.cyna, "build", str(directory), "--output", str(binaries["a"])] + options.build_arg,
                "b": [b_compiler, "build", str(directory), "--output", str(binaries["b"])] + options.compare_build_arg,
            }
        else:
            builds = {
                "cyna": [options.cyna, "build", str(directory), "--output", str(binaries["cyna"])] + options.build_arg,
                "rust": ["rustc", "--edition=2021", str(directory / "main.rs"),
                         "-C", "opt-level=3", "-C", "codegen-units=1", "-o", str(binaries["rust"])],
            }
        c_build = None
        if (directory / "shim.c").exists():
            c_object = build_dir / f"feature-{name}-{options.size}-shim.o"
            c_build = ["clang", "-O2", "-c", str(directory / "shim.c"),
                       "-o", str(c_object)]
            command(c_build)
            if not compare_mode:
                builds["rust"].extend(["-C", f"link-arg={c_object}"])
        for build in builds.values():
            command(build)
        if name == "result_narrowing":
            seed_file.write_bytes((0).to_bytes(4, "little"))
            try:
                for language, binary in binaries.items():
                    lines = command([str(binary)]).splitlines()
                    if len(lines) != TIMED_BATCHES + 1 or lines[-1] != "0":
                        raise RuntimeError(f"{name}: {language} invalid-input result mismatch")
            finally:
                seed_file.write_bytes(INITIAL_SEED.to_bytes(4, "little"))
        expected = independent_checksum(name, operations)
        if options.size == "small" and expected != case["checksum"]:
            raise RuntimeError(f"{name}: expected checksum constant is wrong: {expected}")
        sessions = []
        first = rng.choice(languages)
        for session_index in range(options.sessions):
            order = [first, languages[0] if first == languages[1] else languages[1]]
            if session_index % 2:
                order.reverse()
            timings = {language: read_samples(binaries[language], expected)
                       for language in order}
            sessions.append({"order": order, "batch_nanoseconds": timings})
        flattened = {language: [value for session in sessions
                                for value in session["batch_nanoseconds"][language]]
                     for language in binaries}
        batch_medians = {language: statistics.median(values)
                         for language, values in flattened.items()}
        medians = {language: value / operations
                   for language, value in batch_medians.items()}
        calibrated = all(value >= MIN_MEDIAN_BATCH_NS for value in batch_medians.values())
        parity_eligible = case.get("parity_eligible", True)
        ratio = (medians["cyna"] / medians["rust"]
                 if not compare_mode and calibrated and parity_eligible else None)
        comparison = None
        if compare_mode:
            comparison = {
                "label_a": options.label_a,
                "label_b": options.label_b,
                "ratio_b_over_a": (medians["b"] / medians["a"]
                                   if calibrated else None),
            }
        allocation_stats = None
        if options.alloc_stats:
            stats_env = dict(os.environ, CYNA_ALLOC_STATS="1")
            stats_output = command([str(binaries[languages[0]])],
                                   include_stderr=True, env=stats_env)
            allocation_stats = parse_alloc_stats(stats_output)
            if allocation_stats is None:
                raise RuntimeError(
                    f"{name}: CYNA_ALLOC_STATS=1 produced no allocation stats")
        results[name] = {
            "layer": case.get("layer", "standard library" if name == "list_lifecycle"
                              else "language core"),
            "feature": case["feature"], "maturity": "timed",
            "note": case.get("note"),
            "publication_ready": False, "size": options.size,
            "operations_per_batch": operations,
            "operation_unit": case.get("operation_unit", "one loop iteration"),
            "expected_checksum": expected,
            "source_sha256": {language: hashlib.sha256(
                (directory / ("main.rs" if language == "rust" else "main.cy"))
                .read_bytes()).hexdigest() for language in binaries},
            "canonical_source_sha256": {language: hashlib.sha256(
                (canonical_directory / ("main.rs" if language == "rust" else "main.cy"))
                .read_bytes()).hexdigest() for language in binaries},
            "build_commands": builds, "sessions": sessions,
            "c_build_command": c_build,
            "shim_source_sha256": (hashlib.sha256((directory / "shim.c").read_bytes()).hexdigest()
                                   if c_build else None),
            "batch_median_nanoseconds": batch_medians,
            "batch_range_nanoseconds": {language: [min(values), max(values)]
                                        for language, values in flattened.items()},
            "calibrated": calibrated,
            "parity_eligible": parity_eligible,
            "median_nanoseconds_per_operation": medians,
            "ratio_cyna_over_rust": ratio,
            "comparison": comparison,
            "allocation_stats": allocation_stats,
        }
        if compare_mode:
            print(f"{name}: {options.label_a} {medians['a']:.3f} ns/op, "
                  f"{options.label_b} {medians['b']:.3f} ns/op "
                  f"({comparison['ratio_b_over_a']:.2f}x B/A)"
                  if comparison["ratio_b_over_a"] is not None else
                  f"{name}: raw timings recorded; short batch")
        elif ratio is not None:
            print(f"{name}: Cyna {medians['cyna']:.3f} ns/op, "
                  f"Rust {medians['rust']:.3f} ns/op ({ratio:.2f}x)")
        else:
            reasons = []
            if not calibrated:
                reasons.append("short batch")
            if not parity_eligible:
                reasons.append("different algorithms")
            print(f"{name}: raw timings recorded; no parity ratio "
                  f"({', '.join(reasons)})")
        if allocation_stats is not None:
            print(f"{name}: allocations={allocation_stats['allocations']} "
                  f"bytes={allocation_stats['bytes']} "
                  f"frees={allocation_stats.get('frees', 0)} "
                  f"live={allocation_stats.get('live', 0)}")
        if case.get("note"):
            print(f"{name}: note: {case['note']}")
    report = {
        "schema": 1,
        "lane": "in-process feature timing",
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "host": {"system": platform.system(), "release": platform.release(),
                 "machine": platform.machine(), "processor": platform.processor()},
        "tools": {"cyna": command([options.cyna, "version", "--verbose"],
                                   include_stderr=True).strip(),
                  "rustc": command(["rustc", "--version", "--verbose"]).strip(),
                  "clang": (command(["clang", "--version"]).splitlines()[0]
                            if any((ROOT / "feature" / name / "shim.c").exists() for name in selected) else None)},
        "source_revision": command(["git", "rev-parse", "HEAD"]).strip(),
        "source_status": command(["git", "status", "--short", "--", "test/benchmarks"]).strip(),
        "input": {"seed_hex_le": seed_file.read_bytes().hex(),
                  "sha256": hashlib.sha256(seed_file.read_bytes()).hexdigest(),
                  "integers_txt_sha256": integer_input_sha256},
        "settings": {"sessions": options.sessions, "order_seed": options.seed,
                     "size": options.size,
                     "compare": ({"label_a": options.label_a,
                                  "label_b": options.label_b,
                                  "compiler_a": options.cyna,
                                  "compiler_b": options.compare_cyna or options.cyna,
                                  "build_arg_a": options.build_arg,
                                  "build_arg_b": options.compare_build_arg}
                                 if compare_mode else None),
                     "warmup_batches": WARMUP_BATCHES, "timed_batches": TIMED_BATCHES,
                     "clock": "monotonic clock inside each process"},
        "cases": results,
    }
    if options.baseline:
        baseline = json.loads(options.baseline.read_text())
        baseline_cases = baseline.get("cases", {})
        comparisons = {}
        print("--- Baseline comparison")
        for name, result in results.items():
            key, current = result_metric(result)
            base_key, base = result_metric(baseline_cases.get(name, {}))
            if current is None or base is None or key != base_key or base == 0:
                continue
            ratio = current / base
            comparisons[name] = {"metric": key, "current_ns_per_op": current,
                                 "baseline_ns_per_op": base, "ratio": ratio}
            print(f"{name}: current {current:.3f}, baseline {base:.3f} ({ratio:.2f}x)")
        report["baseline_comparison"] = {
            "path": str(options.baseline.resolve()),
            "source_revision": baseline.get("source_revision"),
            "cases": comparisons,
        }
    output = options.output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2) + "\n")
    print("Lane: in-process feature timing")
    print(f"Raw results: {output}")


if __name__ == "__main__":
    main()
