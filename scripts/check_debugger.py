#!/usr/bin/env python3
"""Run hosted Cyna debugger gates on Apple silicon macOS."""

import argparse
import platform
import shutil
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
LANES = (
    "check_debugger_baseline.py",
    "check_debugger_stepping.py",
    "check_debugger_variables.py",
    "check_debugger_composites.py",
    "check_debugger_simd.py",
    "check_debugger_optimized.py",
    "check_debug_manifest.py",
    "check_debugger_attach.py",
)


def run(args):
    print("+", " ".join(str(arg) for arg in args), flush=True)
    subprocess.run(args, cwd=ROOT, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    parser.add_argument("--skip-build-contracts", action="store_true")
    args = parser.parse_args()

    system = platform.system()
    machine = platform.machine().lower()
    if system != "Darwin" or machine not in ("arm64", "aarch64"):
        print(f"Debugger gates skipped on {system} {machine or 'unknown'}: "
              "hosted Cyna debugger checks require macOS on Apple silicon.")
        return 0

    compiler = args.compiler.resolve()
    if not compiler.is_file():
        raise SystemExit(f"Missing Cyna compiler at {compiler}; run `zig build` first.")
    node = shutil.which("node")
    if node is None:
        raise SystemExit("Debugger gates require Node.js on PATH for the VS Code contract.")
    if shutil.which("xcrun") is None:
        raise SystemExit("Debugger gates require Apple command line tools with xcrun and lldb-dap.")

    if not args.skip_build_contracts:
        run(["zig", "build", "test-build-contracts", "--summary", "all"])
    for lane in LANES:
        run([sys.executable, "-B", str(ROOT / "scripts" / lane), "--compiler", str(compiler)])
    run([node, "--test", str(ROOT / "scripts" / "check_vscode_debug.js")])
    print(f"Hosted Cyna debugger gates passed ({len(LANES)} lanes plus VS Code contract).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
