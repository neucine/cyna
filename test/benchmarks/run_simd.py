#!/usr/bin/env python3
import argparse
import json
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
FIXTURE = Path(__file__).resolve().parent / "simd" / "main.cy"
DRIVER = Path(__file__).resolve().parent / "simd" / "driver.c"

COMMON_FLAGS = ["-O3", "-ffp-contract=off", "-fno-fast-math"]
VARIANTS = {
    "scalar_novec": ["-fno-vectorize", "-fno-slp-vectorize"],
    "scalar_auto": ["-fvectorize", "-fslp-vectorize"],
    "vector": ["-fvectorize", "-fslp-vectorize"],
}
KERNEL_NAMES = (
    "scalar_scale",
    "vector_scale",
    "scalar_poly",
    "vector_poly",
    "scalar_wrap",
    "vector_wrap",
)
WRAPPER_NAMES = {
    "scalar_scale": "bench_scalar_scale",
    "vector_scale": "bench_simd_scale",
    "scalar_poly": "bench_scalar_poly",
    "vector_poly": "bench_simd_poly",
    "scalar_wrap": "bench_scalar_wrap",
    "vector_wrap": "bench_simd_wrap",
}

ARM64_VECTOR_FLOAT = re.compile(
    r"\b(?:fadd|fsub|fmul|fdiv|fmax|fmin|fmaxnm|fminnm|fmla|fmls|fcmp|"
    r"facge|facgt|famax|famin)\.[24]s\b",
    re.IGNORECASE,
)
ARM64_VECTOR_INTEGER = re.compile(
    r"\b(?:add|sub|mul|madd|mla|mls|umin|umax|smin|smax|cmeq|cmhi|cmhs|cmgt)\.[24]s\b",
    re.IGNORECASE,
)
X86_VECTOR_FLOAT = re.compile(
    r"\b(?:v?addps|v?mulps|v?subps|v?divps|v?maxps|v?minps|v?cmpps|"
    r"vfmadd\d*ps|vfmsub\d*ps)\b",
    re.IGNORECASE,
)
X86_VECTOR_INTEGER = re.compile(
    r"\b(?:v?paddd|v?psubd|v?pmulld|v?pmuludq|v?pmaxud|v?pminud|v?pmaxsd|v?pminsd)\b",
    re.IGNORECASE,
)


def run_command(command, **kwargs):
    return subprocess.run(command, check=True, text=True, **kwargs)


def first_line(command):
    completed = run_command(command, capture_output=True)
    lines = completed.stdout.strip().splitlines()
    return lines[0] if lines else ""


def default_clang():
    bundled = Path.home() / ".cyna" / "current" / "llvm" / "bin" / "clang"
    if bundled.exists():
        return str(bundled)
    found = shutil.which("clang")
    if found is None:
        raise SystemExit("clang not found; pass --clang")
    return found


def platform_flags():
    if platform.system() != "Darwin":
        return ["-D_POSIX_C_SOURCE=200809L"]
    sdk = subprocess.run(
        ["xcrun", "--show-sdk-path"], check=False, capture_output=True, text=True
    ).stdout.strip()
    return ["-isysroot", sdk] if sdk else []


def emit_wrapped_ir(cyna, work_dir):
    ir_path = work_dir / "fixture.ll"
    if ir_path.exists():
        ir_path.unlink()
    run_command(
        [str(cyna), "build", str(FIXTURE), "--emit-ll", "--output", str(work_dir / "fixture")],
        capture_output=True,
    )
    if not ir_path.exists():
        raise SystemExit(f"Cyna did not write {ir_path}")
    ir_text = ir_path.read_text()
    ir_text, replacements = re.subn(
        r"(?m)^define i32 @main\(", "define i32 @cyna_benchmark_main(", ir_text
    )
    if replacements != 1:
        raise SystemExit("could not isolate the fixture main function in generated LLVM IR")

    wrappers = []
    for kernel_name in KERNEL_NAMES:
        match = re.search(
            rf"^define void @(cyna_fn_[0-9a-f]+_{kernel_name})\(",
            ir_text,
            re.MULTILINE,
        )
        if match is None:
            raise SystemExit(f"generated LLVM IR has no kernel named {kernel_name}")
        symbol = match.group(1)
        public_name = WRAPPER_NAMES[kernel_name]
        wrappers.append(
            f"\ndefine void @{public_name}(ptr %data, i64 %length) {{\n"
            f"  %{kernel_name}.slice0 = insertvalue {{ ptr, i64 }} undef, ptr %data, 0\n"
            f"  %{kernel_name}.slice = insertvalue {{ ptr, i64 }} "
            f"%{kernel_name}.slice0, i64 %length, 1\n"
            f"  call void @{symbol}({{ ptr, i64 }} %{kernel_name}.slice)\n"
            f"  ret void\n"
            f"}}\n"
        )
    wrapped_path = work_dir / "wrapped.ll"
    wrapped_path.write_text(ir_text + "".join(wrappers))
    return wrapped_path


def compile_variants(clang, wrapped_ir, driver, runtime, work_dir, sysroot_flags):
    driver_object = work_dir / "driver.o"
    run_command(
        [
            clang,
            *sysroot_flags,
            "-O3",
            "-fno-vectorize",
            "-fno-slp-vectorize",
            "-ffp-contract=off",
            "-fno-fast-math",
            "-c",
            str(driver),
            "-o",
            str(driver_object),
        ]
    )

    runtime_libraries = [str(runtime)]
    standard_runtime = runtime.parent / "libcyna_std.a"
    if standard_runtime.exists():
        runtime_libraries.append(str(standard_runtime))

    assemblies = {}
    for variant, vector_flags in VARIANTS.items():
        flags = [*COMMON_FLAGS, *vector_flags]
        assembly_path = work_dir / f"{variant}.s"
        object_path = work_dir / f"{variant}.o"
        executable_path = work_dir / f"bench_{variant}"
        run_command(
            [
                clang,
                *sysroot_flags,
                *flags,
                "-Wno-override-module",
                "-x",
                "ir",
                "-S",
                str(wrapped_ir),
                "-o",
                str(assembly_path),
            ]
        )
        run_command(
            [
                clang,
                *sysroot_flags,
                *flags,
                "-Wno-override-module",
                "-x",
                "ir",
                "-c",
                str(wrapped_ir),
                "-o",
                str(object_path),
            ]
        )
        run_command(
            [
                clang,
                *sysroot_flags,
                str(driver_object),
                str(object_path),
                *runtime_libraries,
                "-o",
                str(executable_path),
            ]
        )
        assemblies[variant] = assembly_path
    return assemblies


def wrapper_symbol(ir_text, kernel_suffix):
    match = re.search(
        rf"^define void @(cyna_fn_[0-9a-f]+_{kernel_suffix})\(",
        ir_text,
        re.MULTILINE,
    )
    if match is None:
        raise SystemExit(f"missing LLVM definition for {kernel_suffix}")
    return match.group(1)


def count_vector_arithmetic(assembly_text, symbol, architecture, integer):
    marker = f"; -- Begin function {symbol}"
    start = assembly_text.find(marker)
    if start < 0:
        raise SystemExit(f"assembly has no function {symbol}")
    end = assembly_text.find("; -- End function", start)
    if end < 0:
        raise SystemExit(f"assembly has no end marker for {symbol}")
    body = assembly_text[start:end]
    if architecture == "arm64":
        pattern = ARM64_VECTOR_INTEGER if integer else ARM64_VECTOR_FLOAT
    else:
        pattern = X86_VECTOR_INTEGER if integer else X86_VECTOR_FLOAT
    return sum(1 for line in body.splitlines() if pattern.search(line))


def benchmark_assembly(assemblies, ir_text):
    architecture = platform.machine().lower()
    if architecture in ("aarch64", "arm64"):
        architecture = "arm64"
    elif architecture in ("amd64", "x86_64"):
        architecture = "x86_64"
    result = {}
    for kernel_suffix in KERNEL_NAMES:
        symbol = wrapper_symbol(ir_text, kernel_suffix)
        result[kernel_suffix] = {}
        for variant, assembly_path in assemblies.items():
            result[kernel_suffix][variant] = count_vector_arithmetic(
                assembly_path.read_text(),
                symbol,
                architecture,
                integer="wrap" in kernel_suffix,
            )
    return result


def main():
    parser = argparse.ArgumentParser(
        description="Compare Cyna scalar, compiler-auto-vectorized, and explicit SIMD kernels."
    )
    parser.add_argument("--cyna", default=str(REPO / "zig-out" / "bin" / "cyna"))
    parser.add_argument("--clang")
    parser.add_argument("--runtime", default=str(REPO / "zig-out" / "lib" / "libcyna.a"))
    parser.add_argument("--work-dir", default=str(REPO / "test" / "benchmarks" / "build" / "simd"))
    parser.add_argument("--output", help="write the JSON report here")
    parser.add_argument("--length", type=int, default=1048573)
    parser.add_argument("--repeats", type=int, default=32)
    parser.add_argument("--rounds", type=int, default=9)
    parser.add_argument("--warmups", type=int, default=3)
    options = parser.parse_args()
    clang = options.clang or default_clang()

    if options.length <= 0 or options.repeats <= 0 or options.warmups < 0:
        parser.error("length and repeats must be positive; warmups cannot be negative")
    if options.rounds <= 0 or options.rounds > 16:
        parser.error("rounds must be between 1 and 16")

    work_dir = Path(options.work_dir).resolve()
    work_dir.mkdir(parents=True, exist_ok=True)
    output_path = (
        Path(options.output).resolve() if options.output else work_dir / "results.json"
    )

    wrapped_ir = emit_wrapped_ir(options.cyna, work_dir)
    sysroot_flags = platform_flags()
    assemblies = compile_variants(
        clang,
        wrapped_ir,
        DRIVER,
        Path(options.runtime).resolve(),
        work_dir,
        sysroot_flags,
    )
    ir_text = wrapped_ir.read_text()
    assembly_counts = benchmark_assembly(assemblies, ir_text)

    measurements = {}
    for variant in VARIANTS:
        executable = work_dir / f"bench_{variant}"
        completed = run_command(
            [
                str(executable),
                "--length",
                str(options.length),
                "--repeats",
                str(options.repeats),
                "--rounds",
                str(options.rounds),
                "--warmups",
                str(options.warmups),
            ],
            capture_output=True,
        )
        lines = [line for line in completed.stdout.splitlines() if line.strip()]
        if not lines:
            raise SystemExit(f"{executable} produced no result")
        measurements[variant] = json.loads(lines[-1])

    for variant, result in measurements.items():
        if result["correctness"] != "passed":
            raise SystemExit(f"{variant} failed correctness")
        if set(result["kernels"]) != {"scale", "poly", "wrap"}:
            raise SystemExit("unexpected kernel names in benchmark output")
        for kernel_name, variants in result["kernels"].items():
            for entry in variants.values():
                if len(entry["samples_ns"]) != options.rounds:
                    raise SystemExit("benchmark returned the wrong sample count")

    kernels = {}
    for kernel_name in measurements["scalar_novec"]["kernels"]:
        kernels[kernel_name] = {}
        for variant in VARIANTS:
            entry = dict(measurements[variant]["kernels"][kernel_name][variant])
            entry["vector_arithmetic_instructions"] = assembly_counts[
                f"{'scalar' if variant != 'vector' else 'vector'}_{kernel_name}"
            ][variant]
            kernels[kernel_name][variant] = entry
        novec_rate = kernels[kernel_name]["scalar_novec"]["ns_per_element"]
        auto_rate = kernels[kernel_name]["scalar_auto"]["ns_per_element"]
        for variant, entry in kernels[kernel_name].items():
            entry["g_elements_per_second"] = 1.0 / entry["ns_per_element"]
            entry["speedup_vs_scalar_novec"] = novec_rate / entry["ns_per_element"]
            entry["speedup_vs_scalar_auto"] = auto_rate / entry["ns_per_element"]

    for kernel_name, variants in kernels.items():
        if variants["vector"]["vector_arithmetic_instructions"] == 0:
            raise SystemExit(
                f"{kernel_name}: explicit SIMD produced no vector arithmetic instructions"
            )

    report = {
        "environment": {
            "system": platform.system(),
            "release": platform.release(),
            "machine": platform.machine(),
            "processor": platform.processor(),
            "cyna": first_line([options.cyna, "version", "--verbose"]),
            "clang": first_line([clang, "--version"]),
        },
        "method": {
            "clock": "CLOCK_MONOTONIC" if platform.system() != "Darwin" else "mach_absolute_time",
            "order": "interleaved variants, rotated order each round",
            "summary": "median of per-round elapsed time",
            "workload": "in-place f32 transforms; timing excludes buffer reset",
            "common_flags": COMMON_FLAGS,
            "variants": {name: flags for name, flags in VARIANTS.items()},
            "correctness": "exact f32 bit comparison and leading/trailing guard checks",
        },
        "settings": {
            "length": options.length,
            "repeats": options.repeats,
            "rounds": options.rounds,
            "warmups": options.warmups,
        },
        "assembly_vector_arithmetic_instructions": assembly_counts,
        "kernels": kernels,
    }
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(report, indent=2) + "\n")

    print(
        f"{'kernel':<8} {'variant':<14} {'ns/elem':>9} {'G elem/s':>10} "
        f"{'vs novec':>9} {'vs auto':>8} {'vec ops':>8}"
    )
    for kernel_name, variants in kernels.items():
        for variant, entry in variants.items():
            print(
                f"{kernel_name:<8} {variant:<14} {entry['ns_per_element']:>9.4f} "
                f"{entry['g_elements_per_second']:>10.2f} "
                f"{entry['speedup_vs_scalar_novec']:>8.2f}x "
                f"{entry['speedup_vs_scalar_auto']:>7.2f}x "
                f"{entry['vector_arithmetic_instructions']:>8}"
            )
    print(f"Report: {output_path}")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        if error.stdout:
            sys.stderr.write(error.stdout)
        if error.stderr:
            sys.stderr.write(error.stderr)
        sys.exit(error.returncode or 1)
