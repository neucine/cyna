#!/usr/bin/env python3
"""Check paired ownership behavior without a performance clock."""

import argparse
import hashlib
import json
import platform
import subprocess
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parent
EXPECTED = {"owned_handoff": "57\n", "clone_independence": "1741\n",
            "invalid_cast": "1\n"}


def command(args, *, include_stderr=False):
    result = subprocess.run(args, cwd=ROOT, text=True, capture_output=True, timeout=120)
    if result.returncode:
        raise RuntimeError(f"command failed ({result.returncode}): {args!r}\n"
                           f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}")
    return result.stdout + result.stderr if include_stderr else result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cyna", default="cyna")
    parser.add_argument("--output", type=Path,
                        default=ROOT / "results" / "correctness-local.json")
    options = parser.parse_args()
    build_dir = ROOT / "build"
    build_dir.mkdir(exist_ok=True)
    results = {}
    for name, expected in EXPECTED.items():
        directory = ROOT / "correctness" / name
        binaries = {language: build_dir / f"correctness-{name}-{language}"
                    for language in ("cyna", "rust")}
        builds = {
            "cyna": [options.cyna, "build", str(directory), "--output", str(binaries["cyna"])],
            "rust": ["rustc", "--edition=2021", str(directory / "main.rs"),
                     "-C", "opt-level=3", "-o", str(binaries["rust"])],
        }
        for build in builds.values():
            command(build)
        actual = {language: command([str(binary)]) for language, binary in binaries.items()}
        if any(output != expected for output in actual.values()):
            raise RuntimeError(f"{name}: output mismatch: {actual!r}, expected {expected!r}")
        results[name] = {
            "expected_stdout": expected, "actual_stdout": actual,
            "build_commands": builds,
            "source_sha256": {language: hashlib.sha256(
                (directory / ("main.cy" if language == "cyna" else "main.rs"))
                .read_bytes()).hexdigest() for language in binaries},
        }
        print(f"{name}: passed")
    name = "invalid_bounds"
    directory = ROOT / "correctness" / name
    binaries = {language: build_dir / f"correctness-{name}-{language}"
                for language in ("cyna", "rust")}
    builds = {
        "cyna": [options.cyna, "build", str(directory), "--output", str(binaries["cyna"])],
        "rust": ["rustc", "--edition=2021", str(directory / "main.rs"),
                 "-C", "opt-level=3", "-o", str(binaries["rust"])],
    }
    for build in builds.values():
        command(build)
    failures = {}
    for language, binary in binaries.items():
        run = subprocess.run([str(binary)], cwd=ROOT, text=True,
                             capture_output=True, timeout=120)
        if run.returncode == 0 or run.stdout or "index out of bounds" not in run.stderr:
            raise RuntimeError(f"{name}: {language} did not fail on the invalid index: {run!r}")
        failures[language] = {"exit_code": run.returncode,
                              "diagnostic": next(line for line in run.stderr.splitlines()
                                                 if "index out of bounds" in line)}
    results[name] = {
        "expected": "nonzero exit and index out of bounds diagnostic",
        "actual": failures, "build_commands": builds,
        "source_sha256": {language: hashlib.sha256(
            (directory / ("main.cy" if language == "cyna" else "main.rs"))
            .read_bytes()).hexdigest() for language in binaries},
    }
    print(f"{name}: passed")
    report = {"schema": 1, "lane": "correctness", "timestamp_utc":
              datetime.now(timezone.utc).isoformat(),
              "host": {"system": platform.system(), "release": platform.release(),
                       "machine": platform.machine()},
              "tools": {"cyna": command([options.cyna, "version", "--verbose"],
                                         include_stderr=True).strip(),
                        "rustc": command(["rustc", "--version", "--verbose"]).strip()},
              "cases": results}
    output = options.output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2) + "\n")
    print(f"Results: {output}")


if __name__ == "__main__":
    main()
