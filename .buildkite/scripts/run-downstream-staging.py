#!/usr/bin/env python3
"""Download the host candidate archive and run the downstream staging gate."""

from __future__ import annotations

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

import release_distribution


def platform_step_suffix(host: str) -> str:
    if host.endswith("-apple-darwin"):
        return "macos"
    if host.endswith("-linux-gnu"):
        return "linux"
    raise SystemExit(f"downstream staging is not configured for {host}")


def find_downloaded_archive(directory: Path, host: str) -> Path:
    matches = sorted(directory.resolve().rglob(f"{host}.tar.gz"))
    if len(matches) != 1:
        raise SystemExit(
            f"expected one downloaded {host}.tar.gz under {directory}, found {len(matches)}"
        )
    return matches[0]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--step-prefix", default="verify", help="candidate verification step prefix")
    parser.add_argument("--version", default=None)
    parser.add_argument("--repos", default=None, help="comma-separated repositories to stage")
    parser.add_argument("--advisory", default=None, help="comma-separated advisory repositories")
    args = parser.parse_args()

    version = args.version or subprocess.check_output(
        ["buildkite-agent", "meta-data", "get", "release_version"], text=True
    ).strip()
    host = release_distribution.detect_host()
    step = f"{args.step_prefix}-{platform_step_suffix(host)}"

    with tempfile.TemporaryDirectory(prefix="cyna-downstream-archive.") as tmp:
        directory = Path(tmp)
        subprocess.run(
            [
                "buildkite-agent",
                "artifact",
                "download",
                f"dist/distributions/{version}/{host}.tar.gz",
                str(directory),
                "--step",
                step,
            ],
            cwd=ROOT,
            check=True,
        )
        archive = find_downloaded_archive(directory, host)
        command = [
            sys.executable,
            str(ROOT / "scripts/verify_downstream.py"),
            "--version",
            version,
            "--host",
            host,
            "--archive",
            str(archive),
            "--repos-root",
            str(ROOT.parent),
        ]
        if args.repos:
            command.extend(["--repos", args.repos])
        if args.advisory:
            command.extend(["--advisory", args.advisory])
        result = subprocess.run(command, cwd=ROOT)

    evidence = ROOT / "dist/release/state/downstream.json"
    if evidence.is_file():
        subprocess.run(
            ["buildkite-agent", "artifact", "upload", str(evidence.relative_to(ROOT))],
            cwd=ROOT,
            check=False,
        )
    logs = ROOT / "dist/release/state/downstream"
    if logs.is_dir():
        subprocess.run(
            ["buildkite-agent", "artifact", "upload", "dist/release/state/downstream/*.log"],
            cwd=ROOT,
            check=False,
        )
    return result.returncode


if __name__ == "__main__":
    sys.exit(main())
