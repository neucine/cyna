import importlib.util
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / ".buildkite/scripts/run-downstream-staging.py"
SPEC = importlib.util.spec_from_file_location("run_downstream_staging", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
run_downstream_staging = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(run_downstream_staging)


class RunDownstreamStagingTests(unittest.TestCase):
    def test_finds_archive_at_buildkite_artifact_path(self):
        with tempfile.TemporaryDirectory(prefix="cyna-staging-download.") as tmp:
            directory = Path(tmp)
            archive = (
                directory
                / "dist/distributions/0.9.4/aarch64-apple-darwin.tar.gz"
            )
            archive.parent.mkdir(parents=True)
            archive.write_bytes(b"archive")
            self.assertEqual(
                run_downstream_staging.find_downloaded_archive(
                    directory, "aarch64-apple-darwin"
                ),
                archive.resolve(),
            )

    def test_rejects_missing_or_duplicate_archive(self):
        with tempfile.TemporaryDirectory(prefix="cyna-staging-download.") as tmp:
            directory = Path(tmp)
            with self.assertRaises(SystemExit):
                run_downstream_staging.find_downloaded_archive(
                    directory, "aarch64-apple-darwin"
                )
            for prefix in ("one", "two"):
                archive = directory / prefix / "aarch64-apple-darwin.tar.gz"
                archive.parent.mkdir()
                archive.write_bytes(b"archive")
            with self.assertRaises(SystemExit):
                run_downstream_staging.find_downloaded_archive(
                    directory, "aarch64-apple-darwin"
                )


if __name__ == "__main__":
    unittest.main()
