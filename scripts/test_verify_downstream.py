import io
import json
import os
import subprocess
import tarfile
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

import verify_downstream


class VerifyDownstreamTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="cyna-downstream-test.")
        self.root = Path(self.tmp.name)
        self.repos = self.root / "repos"
        self.repos.mkdir()
        self.version = "9.9.9"
        self.host = "aarch64-apple-darwin"
        self.archive = self.root / f"{self.host}.tar.gz"
        self.write_candidate_archive()
        self.control = self.root / "control-cyna"
        self.control.write_text("#!/bin/sh\necho 'cyna 9.9.8'\n", encoding="utf-8")
        self.control.chmod(0o755)

    def tearDown(self):
        self.tmp.cleanup()

    def write_candidate_archive(self):
        script = f"#!/bin/sh\nif [ \"$1\" = version ]; then echo 'cyna {self.version}'; fi\n"
        payload = script.encode("utf-8")
        with tarfile.open(self.archive, "w:gz") as bundle:
            info = tarfile.TarInfo(f"{self.host}/bin/cyna")
            info.size = len(payload)
            info.mode = 0o755
            bundle.addfile(info, io.BytesIO(payload))

    def write_gate(self, name, body):
        repo = self.repos / name
        script = repo / ".buildkite/scripts/fast-checks.sh"
        script.parent.mkdir(parents=True)
        script.write_text("#!/usr/bin/env bash\nset -euo pipefail\n" + body, encoding="utf-8")
        script.chmod(0o755)

    def run_staging(self, repos, *extra):
        output = self.root / "downstream.json"
        log_dir = self.root / "logs"
        args = [
            "--version", self.version,
            "--host", self.host,
            "--archive", str(self.archive),
            "--repos-root", str(self.repos),
            "--repos", repos,
            "--control-compiler", str(self.control),
            "--output", str(output),
            "--log-dir", str(log_dir),
            "--timeout", "60",
            *extra,
        ]
        with redirect_stdout(io.StringIO()):
            code = verify_downstream.main(args)
        return code, json.loads(output.read_text(encoding="utf-8"))

    def test_passing_repository_records_evidence(self):
        self.write_gate("good", 'test "$("$CYNA" version)" = "cyna $CYNA_EXPECT_VERSION"\n')
        code, evidence = self.run_staging("good")
        self.assertEqual(code, 0)
        self.assertEqual(evidence["result"], "passed")
        self.assertEqual(len(evidence["archive_sha256"]), 64)
        self.assertEqual(evidence["repos"][0]["status"], "passed")
        self.assertEqual(evidence["repos"][0]["classification"], "passed")
        self.assertEqual(evidence["repos"][0]["revision"], None)
        self.assertIsNone(evidence["repos"][0]["worktree_dirty"])

    def test_resolves_buildkite_pipeline_checkout_suffix(self):
        self.write_gate("cava-ci", 'test "$("$CYNA" version)" = "cyna $CYNA_EXPECT_VERSION"\n')
        code, evidence = self.run_staging("cava")
        self.assertEqual(code, 0)
        repo = evidence["repos"][0]
        self.assertEqual(repo["repository"], "cava")
        self.assertEqual(Path(repo["repository_root"]), (self.repos / "cava-ci").resolve())
        self.assertEqual(repo["status"], "passed")

    def test_prefers_exact_repository_over_pipeline_checkout(self):
        self.write_gate("cava", "exit 0\n")
        self.write_gate("cava-ci", "exit 1\n")
        code, evidence = self.run_staging("cava")
        self.assertEqual(code, 0)
        self.assertEqual(
            Path(evidence["repos"][0]["repository_root"]),
            (self.repos / "cava").resolve(),
        )

    def test_records_dirty_worktree(self):
        self.write_gate("dirty", "exit 0\n")
        repo = self.repos / "dirty"
        subprocess.run(["git", "init", "-q"], cwd=repo, check=True)
        subprocess.run(
            ["git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "add", "."],
            cwd=repo,
            check=True,
        )
        subprocess.run(
            ["git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "initial"],
            cwd=repo,
            check=True,
        )
        code, evidence = self.run_staging("dirty")
        self.assertEqual(code, 0)
        self.assertFalse(evidence["repos"][0]["worktree_dirty"])
        (repo / "changed.txt").write_text("changed\n", encoding="utf-8")
        code, evidence = self.run_staging("dirty")
        self.assertEqual(code, 0)
        self.assertTrue(evidence["repos"][0]["worktree_dirty"])

    def test_failure_with_passing_control_is_candidate_regression(self):
        self.write_gate("regressed", 'test "$CYNA_EXPECT_VERSION" != "9.9.9"\n')
        code, evidence = self.run_staging("regressed")
        self.assertEqual(code, 1)
        self.assertEqual(evidence["result"], "failed")
        repo = evidence["repos"][0]
        self.assertEqual(repo["status"], "failed")
        self.assertEqual(repo["classification"], "candidate_regression")
        self.assertEqual(repo["control"]["status"], "passed")
        self.assertEqual(evidence["control"]["version"], "9.9.8")

    def test_failure_with_failing_control_is_preexisting(self):
        self.write_gate("broken", "exit 1\n")
        code, evidence = self.run_staging("broken")
        self.assertEqual(code, 1)
        self.assertEqual(evidence["repos"][0]["classification"], "preexisting_or_environment")

    def test_missing_repository_requires_allow_missing(self):
        code, evidence = self.run_staging("absent")
        self.assertEqual(code, 1)
        self.assertEqual(evidence["repos"][0]["status"], "skipped")
        code, evidence = self.run_staging("absent", "--allow-missing")
        self.assertEqual(code, 0)
        self.assertEqual(evidence["result"], "passed")

    def test_advisory_failure_does_not_block(self):
        self.write_gate("advisory-fail", "exit 1\n")
        code, evidence = self.run_staging("advisory-fail", "--advisory", "advisory-fail")
        self.assertEqual(code, 0)
        self.assertEqual(evidence["result"], "passed")
        self.assertTrue(evidence["repos"][0]["advisory"])

    def test_merge_keeps_results_from_a_previous_run(self):
        self.write_gate("first", "exit 0\n")
        self.write_gate("second", "exit 0\n")
        self.run_staging("first")
        code, evidence = self.run_staging("second", "--merge")
        self.assertEqual(code, 0)
        names = [repo["repository"] for repo in evidence["repos"]]
        self.assertEqual(names, ["first", "second"])


if __name__ == "__main__":
    unittest.main()
