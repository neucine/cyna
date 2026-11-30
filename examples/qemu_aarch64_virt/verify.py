#!/usr/bin/env python3
"""Build and boot the QEMU AArch64 seed board, checking its UART output."""

from pathlib import Path
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[2]
PROJECT = Path(__file__).resolve().parent
IMAGE = PROJECT / "build" / "qemu-aarch64-virt.elf"
EXPECTED = b"Cyna QEMU AArch64: 42\n"


def main() -> int:
    subprocess.run([str(ROOT / "zig-out/bin/cyna"), "build", str(PROJECT)], cwd=ROOT, check=True)
    command = [
        "qemu-system-aarch64",
        "-machine", "virt",
        "-cpu", "cortex-a53",
        "-nographic",
        "-kernel", str(IMAGE),
    ]
    try:
        result = subprocess.run(command, capture_output=True, timeout=4, check=False)
        output = result.stdout
    except subprocess.TimeoutExpired as exc:
        output = exc.stdout or b""
    if EXPECTED not in output:
        sys.stderr.write(f"expected {EXPECTED!r} in QEMU UART output; got {output[:300]!r}\n")
        return 1
    print("QEMU UART output verified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
