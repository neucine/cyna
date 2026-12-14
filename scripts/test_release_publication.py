import importlib.util
import json
import unittest
from pathlib import Path
from unittest.mock import patch

import release_distribution


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("publish_release", ROOT / ".buildkite/scripts/publish-release.py")
publish_release = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(publish_release)


class RemoteTagTests(unittest.TestCase):
    def test_prefers_peeled_annotated_tag_commit(self):
        output = "\n".join([
            "aaa\trefs/tags/v0.5.4",
            "bbb\trefs/tags/v0.5.4^{}",
        ])
        self.assertEqual(publish_release.parse_remote_tag(output, "v0.5.4"), "bbb")

    def test_accepts_lightweight_tag(self):
        output = "aaa\trefs/tags/v0.5.4"
        self.assertEqual(publish_release.parse_remote_tag(output, "v0.5.4"), "aaa")

    def test_ignores_unrelated_tags(self):
        output = "aaa\trefs/tags/v0.5.3\nbbb\trefs/tags/v0.5.4-beta.1"
        self.assertIsNone(publish_release.parse_remote_tag(output, "v0.5.4"))


class ReleaseLookupTests(unittest.TestCase):
    @patch.object(publish_release.time, "sleep")
    @patch.object(publish_release.time, "monotonic", side_effect=[0, 0, 5])
    @patch.object(publish_release, "run")
    def test_waits_for_new_draft_release_to_appear(self, run, monotonic, sleep):
        run.side_effect = ["[]", json.dumps([{"tag_name": "v0.5.4", "id": 1}])]
        self.assertEqual(publish_release.find_release("v0.5.4", wait_seconds=5), {"tag_name": "v0.5.4", "id": 1})
        sleep.assert_called_once_with(1)

    @patch.object(publish_release.time, "sleep")
    @patch.object(publish_release, "run", return_value="[]")
    def test_does_not_wait_when_polling_is_disabled(self, run, sleep):
        self.assertIsNone(publish_release.find_release("v0.5.4"))
        sleep.assert_not_called()


class ReleaseCreationTests(unittest.TestCase):
    @patch.object(publish_release, "run")
    def test_uses_release_id_from_creation_response(self, run):
        run.return_value = json.dumps({
            "id": 466693308,
            "tag_name": "v0.6.0",
            "draft": True,
            "html_url": "https://github.com/neucine/cyna/releases/tag/untagged-example",
        })
        notes = ROOT / "docs/RELEASE_0_6_0.md"
        release = publish_release.create_or_get_draft_release("0.6.0", notes)
        self.assertEqual(release["id"], 466693308)
        self.assertEqual(run.call_count, 1)
        args = run.call_args.args
        self.assertIn("repos/neucine/cyna/releases", args)
        self.assertIn("tag_name=v0.6.0", args)
        self.assertIn("draft=true", args)
        self.assertIn("prerelease=false", args)

    @patch.object(publish_release, "run")
    def test_uploads_asset_to_known_release_id(self, run):
        path = ROOT / "dist/release/example.zip"
        publish_release.upload_release_asset(466693308, path)
        args = run.call_args.args
        self.assertIn(
            "https://uploads.github.com/repos/neucine/cyna/releases/466693308/assets?name=example.zip",
            args,
        )
        self.assertIn("Content-Type: application/octet-stream", args)
        self.assertIn(str(path), args)


class HomepageVersionTests(unittest.TestCase):
    def test_homepage_accepts_hero_version(self):
        homepage = '<h1 class="heading"><span>Cyna 0.5.4</span></h1>'
        self.assertTrue(release_distribution.homepage_mentions_version(homepage, "0.5.4"))

    def test_homepage_accepts_navigation_version(self):
        homepage = '<a href="https://github.com/neucine/cyna/releases/tag/v0.5.4">v0.5.4</a>'
        self.assertTrue(release_distribution.homepage_mentions_version(homepage, "0.5.4"))

    def test_homepage_rejects_previous_release(self):
        homepage = "<span>Cyna 0.5.3</span><span>v0.5.3</span>"
        self.assertFalse(release_distribution.homepage_mentions_version(homepage, "0.5.4"))


class SiteReleaseVerificationTests(unittest.TestCase):
    @patch.object(release_distribution.time, "sleep")
    @patch.object(release_distribution.time, "monotonic", side_effect=[0, 0])
    @patch.object(release_distribution, "fetch_site_text")
    def test_retries_until_all_site_assets_match(self, fetch_site_text, monotonic, sleep):
        fetch_site_text.side_effect = [
            "<span>Cyna 0.5.3</span>",
            'CYNA_RELEASE_VERSION="${CYNA_RELEASE_VERSION:-0.5.3}"',
            "else { '0.5.3' })",
            "<span>Cyna 0.5.4</span>",
            'CYNA_RELEASE_VERSION="${CYNA_RELEASE_VERSION:-0.5.4}"',
            "else { '0.5.4' })",
        ]
        release_distribution.verify_site_release("0.5.4", timeout=120, poll_interval=3)
        self.assertEqual(fetch_site_text.call_count, 6)
        sleep.assert_called_once_with(3)

    def test_accepts_matching_site_assets(self):
        self.assertEqual(
            release_distribution.site_release_mismatches(
                "0.5.4",
                "<span>Cyna 0.5.4</span>",
                'CYNA_RELEASE_VERSION="${CYNA_RELEASE_VERSION:-0.5.4}"',
                "else { '0.5.4' })",
            ),
            [],
        )

    def test_reports_each_stale_site_asset(self):
        mismatches = release_distribution.site_release_mismatches(
            "0.5.4",
            "<span>Cyna 0.5.3</span>",
            'CYNA_RELEASE_VERSION="${CYNA_RELEASE_VERSION:-0.5.3}"',
            "else { '0.5.3' })",
        )
        self.assertEqual(len(mismatches), 3)


if __name__ == "__main__":
    unittest.main()
