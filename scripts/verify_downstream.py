#!/usr/bin/env python3
"""Run sibling repository gates against an unpublished Cyna candidate archive."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

import release_distribution


ROOT = Path(__file__).resolve().parent.parent
DEFAULT_REPOS = ["cava", "cory", "tensor"]
GATE_SCRIPT = Path(".buildkite/scripts/fast-checks.sh")


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def git_revision(path: Path) -> str | None:
    result = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=path,
        capture_output=True,
        text=True,
    )
    return result.stdout.strip() if result.returncode == 0 else None


def git_worktree_dirty(path: Path) -> bool | None:
    result = subprocess.run(
        ["git", "status", "--porcelain", "--untracked-files=normal"],
        cwd=path,
        capture_output=True,
        text=True,
    )
    return bool(result.stdout.strip()) if result.returncode == 0 else None


def resolve_repository_root(name: str, repos_root: Path) -> Path:
    """Find a sibling checkout in local or Buildkite pipeline layout."""
    candidates = (repos_root / name, repos_root / f"{name}-ci")
    for candidate in candidates:
        if (candidate / GATE_SCRIPT).is_file():
            return candidate
    for candidate in candidates:
        if candidate.is_dir():
            return candidate
    return repos_root / name


def compiler_version(binary: Path) -> str:
    result = subprocess.run(
        [str(binary), "version"],
        capture_output=True,
        text=True,
        timeout=60,
    )
    if result.returncode != 0:
        raise SystemExit(f"compiler version check failed for {binary}: {result.stderr.strip()}")
    return result.stdout.strip() or result.stderr.strip()


def install_candidate(version: str, host: str, archive: Path) -> Path:
    home_root = Path(tempfile.mkdtemp(prefix="cyna-downstream-install."))
    install_root = home_root / ".cyna"
    env = os.environ.copy()
    env["CYNA_INSTALL_ROOT"] = str(install_root)
    env["HOME"] = str(home_root)
    env["CYNA_DISTRIBUTION_URL"] = archive.resolve().as_uri()
    result = subprocess.run(
        [str(ROOT / "scripts/install_distribution.sh"), version, host],
        env=env,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        shutil.rmtree(install_root, ignore_errors=True)
        raise SystemExit(
            f"candidate install failed: {result.stderr.strip() or result.stdout.strip()}"
        )
    binary = install_root / version / "bin/cyna"
    if not binary.is_file():
        shutil.rmtree(install_root, ignore_errors=True)
        raise SystemExit(f"installed candidate binary is missing: {binary}")
    return binary


def run_gate(
    repo_root: Path,
    compiler: Path,
    expected_version: str,
    *,
    timeout: int,
    log_path: Path,
    home: Path | None = None,
) -> dict:
    script = repo_root / GATE_SCRIPT
    env = os.environ.copy()
    env["CYNA"] = str(compiler)
    env["CYNA_EXPECT_VERSION"] = expected_version
    if home is not None:
        env["HOME"] = str(home)
        env["CYNA_INSTALL_ROOT"] = str(home / ".cyna")
    started = time.monotonic()
    status = "passed"
    exit_code: int | None = 0
    timed_out = False
    with log_path.open("w", encoding="utf-8") as log:
        cache_paths = [
            repo_root / ".zig-cache",
            repo_root / ".cyna-cache",
        ]
        zig_global_cache = env.get("ZIG_GLOBAL_CACHE_DIR")
        if zig_global_cache:
            cache_paths.append(Path(zig_global_cache))
        log.write(f"runner platform: {sys.platform}\n")
        log.write(f"home: {env.get('HOME', '')}\n")
        log.write(f"cyna install root: {env.get('CYNA_INSTALL_ROOT', '')}\n")
        for cache_path in cache_paths:
            if not str(cache_path):
                continue
            try:
                cache_state = "present" if cache_path.exists() else "missing"
                cache_size = subprocess.run(
                    ["du", "-sh", str(cache_path)],
                    capture_output=True,
                    text=True,
                    check=False,
                ).stdout.strip()
            except OSError:
                cache_state = "unavailable"
                cache_size = ""
            log.write(f"cache: {cache_path} {cache_state} {cache_size}\n")
        log.write(f"$ CYNA={compiler} CYNA_EXPECT_VERSION={expected_version} bash {script}\n")
        try:
            result = subprocess.run(
                ["bash", str(script)],
                cwd=repo_root,
                env=env,
                stdout=log,
                stderr=subprocess.STDOUT,
                timeout=timeout,
            )
            exit_code = result.returncode
        except subprocess.TimeoutExpired:
            timed_out = True
            exit_code = None
            status = "timeout"
            log.write(f"\n[timed out after {timeout}s]\n")
    if not timed_out and exit_code != 0:
        status = "failed"
    return {
        "status": status,
        "exit_code": exit_code,
        "timed_out": timed_out,
        "duration_seconds": round(time.monotonic() - started, 2),
        "log": str(log_path),
    }


def stage_repo(
    name: str,
    repos_root: Path,
    candidate: Path,
    version: str,
    control: Path | None,
    control_version: str | None,
    *,
    timeout: int,
    log_dir: Path,
    allow_missing: bool,
    candidate_home: Path | None = None,
) -> dict:
    repo_root = resolve_repository_root(name, repos_root)
    script = repo_root / GATE_SCRIPT
    evidence: dict = {
        "repository": name,
        "revision": None,
        "worktree_dirty": None,
        "repository_root": str(repo_root),
        "command": f"bash {GATE_SCRIPT}",
        "status": "skipped",
        "classification": "not_run",
    }
    if not repo_root.is_dir() or not script.is_file():
        evidence["reason"] = "repository or gate script is missing"
        evidence["allow_missing"] = allow_missing
        return evidence

    evidence["revision"] = git_revision(repo_root)
    evidence["worktree_dirty"] = git_worktree_dirty(repo_root)
    candidate_result = run_gate(
        repo_root,
        candidate,
        version,
        timeout=timeout,
        log_path=log_dir / f"{name}-candidate.log",
        home=candidate_home,
    )
    evidence["candidate"] = candidate_result
    if candidate_result["status"] == "passed":
        evidence["status"] = "passed"
        evidence["classification"] = "passed"
        return evidence

    evidence["status"] = candidate_result["status"]
    if control is None or control_version is None:
        evidence["classification"] = "unclassified"
        return evidence

    control_result = run_gate(
        repo_root,
        control,
        control_version,
        timeout=timeout,
        log_path=log_dir / f"{name}-control.log",
    )
    evidence["control"] = control_result
    if control_result["status"] == "passed":
        evidence["classification"] = "candidate_regression"
    else:
        evidence["classification"] = "preexisting_or_environment"
    return evidence


def control_compiler(override: Path | None, candidate_version: str) -> tuple[Path | None, str | None]:
    path = override if override is not None else Path.home() / ".cyna/current/bin/cyna"
    if not path.is_file() or not os.access(path, os.X_OK):
        return None, None
    reported = compiler_version(path)
    version = reported.removeprefix("cyna ")
    if version == candidate_version:
        return None, None
    return path, version


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", default=None, help="candidate version, defaults to build.zig")
    parser.add_argument("--host", default=None, help="candidate target host")
    parser.add_argument("--archive", type=Path, default=None, help="candidate archive")
    parser.add_argument("--repos-root", type=Path, default=ROOT.parent, help="directory holding sibling checkouts")
    parser.add_argument("--repos", default=",".join(DEFAULT_REPOS), help="comma-separated repository names")
    parser.add_argument("--advisory", default="", help="comma-separated repositories that do not block")
    parser.add_argument("--control-compiler", type=Path, default=None, help="previous stable compiler for attribution")
    parser.add_argument("--no-control", action="store_true", help="do not run a control compiler on failure")
    parser.add_argument("--timeout", type=int, default=1800, help="seconds allowed for each repository gate")
    parser.add_argument("--output", type=Path, default=ROOT / "dist/release/state/downstream.json")
    parser.add_argument("--log-dir", type=Path, default=ROOT / "dist/release/state/downstream")
    parser.add_argument("--allow-missing", action="store_true", help="treat missing repositories as skipped")
    parser.add_argument("--merge", action="store_true", help="merge results into existing evidence for the same candidate")
    args = parser.parse_args(argv)

    version = args.version or release_distribution.infer_version(ROOT)
    host = args.host or release_distribution.detect_host()
    archive = args.archive or ROOT / f"dist/distributions/{version}/{host}.tar.gz"
    if not archive.is_file():
        raise SystemExit(f"candidate archive is missing: {archive}")

    repos = [name.strip() for name in args.repos.split(",") if name.strip()]
    advisory = {name.strip() for name in args.advisory.split(",") if name.strip()}
    args.log_dir.mkdir(parents=True, exist_ok=True)
    archive_sha256 = sha256_file(archive)
    commit = git_revision(ROOT)
    merged: dict[str, dict] = {}
    if args.merge and args.output.is_file():
        previous = json.loads(args.output.read_text(encoding="utf-8"))
        if (
            previous.get("version") == version
            and previous.get("archive_sha256") == archive_sha256
            and previous.get("commit") == commit
        ):
            merged = {entry["repository"]: entry for entry in previous.get("repos", [])}

    control_path, control_version = (None, None)
    if not args.no_control:
        control_path, control_version = control_compiler(args.control_compiler, version)

    started = time.monotonic()
    print(f"installing candidate cyna {version} from {archive}", flush=True)
    candidate = install_candidate(version, host, archive)
    install_root = candidate.parents[2]
    candidate_sha256 = sha256_file(candidate)
    try:
        reported = compiler_version(candidate)
        if reported != f"cyna {version}":
            raise SystemExit(f"installed candidate reports {reported!r}, expected cyna {version}")
        results = []
        for name in repos:
            print(f"staging {name} with cyna {version}", flush=True)
            result = stage_repo(
                name,
                args.repos_root.resolve(),
                candidate,
                version,
                control_path,
                control_version,
                timeout=args.timeout,
                log_dir=args.log_dir,
                allow_missing=args.allow_missing,
                candidate_home=install_root.parent,
            )
            result["advisory"] = name in advisory
            results.append(result)
            merged[name] = result
            print(
                f"  {name}: {result['status']} ({result['classification']})",
                flush=True,
            )
    finally:
        shutil.rmtree(install_root, ignore_errors=True)

    all_results = list(merged.values()) if args.merge else results
    blocking_failed = [
        result
        for result in all_results
        if not result["advisory"]
        and (
            result["status"] not in ("passed", "skipped")
            or (result["status"] == "skipped" and not result.get("allow_missing"))
        )
    ]
    evidence = {
        "version": version,
        "host": host,
        "commit": commit,
        "archive": str(archive.resolve()),
        "archive_sha256": archive_sha256,
        "candidate": {
            "version": reported,
            "compiler_sha256": candidate_sha256,
        },
        "control": {
            "path": str(control_path) if control_path else None,
            "version": control_version,
        },
        "repos": all_results,
        "result": "failed" if blocking_failed else "passed",
        "duration_seconds": round(time.monotonic() - started, 2),
        "completed": utc_now(),
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {args.output}")
    print(f"downstream staging: {evidence['result']}")
    return 1 if blocking_failed else 0


if __name__ == "__main__":
    sys.exit(main())
