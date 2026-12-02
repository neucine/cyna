import importlib.util
import json
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "detect_merged_release", ROOT / ".buildkite/scripts/detect-merged-release.py"
)
detect_merged_release = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(detect_merged_release)


class CommitMessageTests(unittest.TestCase):
    def test_extracts_squash_merge_pull_number(self):
        self.assertEqual(
            detect_merged_release.pull_number_from_commit_message(
                "Release Cyna 0.6.0 (#14)\n\n* Prepare release"
            ),
            14,
        )

    def test_extracts_merge_commit_pull_number(self):
        self.assertEqual(
            detect_merged_release.pull_number_from_commit_message(
                "Merge pull request #14 from neucine/release/v0.6.0"
            ),
            14,
        )

    def test_ignores_unrelated_commit(self):
        self.assertIsNone(
            detect_merged_release.pull_number_from_commit_message("Fix release detection")
        )


class PullCandidateTests(unittest.TestCase):
    @patch.object(detect_merged_release, "command")
    def test_falls_back_to_squash_commit_pull_number(self, command):
        commit = "2b46bd5"
        pull = {"number": 14, "merge_commit_sha": commit}
        command.side_effect = [
            "[]",
            json.dumps({"commit": {"message": "Release Cyna 0.6.0 (#14)"}}),
            json.dumps(pull),
        ]
        self.assertEqual(detect_merged_release.pull_candidates(commit), [pull])
        self.assertEqual(command.call_count, 3)

    @patch.object(detect_merged_release, "command")
    def test_falls_back_to_exact_merge_sha(self, command):
        commit = "2b46bd5"
        pull = {"number": 14, "merge_commit_sha": commit}
        command.side_effect = [
            "[]",
            json.dumps({"commit": {"message": "Release without a pull number"}}),
            json.dumps([[{"number": 13, "merge_commit_sha": "other"}, pull]]),
        ]
        self.assertEqual(detect_merged_release.pull_candidates(commit), [pull])

    @patch.object(detect_merged_release, "command")
    def test_prefers_direct_commit_associations(self, command):
        pull = {"number": 14}
        command.return_value = json.dumps([pull])
        self.assertEqual(detect_merged_release.pull_candidates("abc123"), [pull])
        command.assert_called_once_with(
            "gh", "api", "repos/neucine/cyna/commits/abc123/pulls"
        )


if __name__ == "__main__":
    unittest.main()
