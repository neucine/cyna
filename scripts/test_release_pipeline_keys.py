import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
PIPELINES = (
    ROOT / ".buildkite/ci.yml",
    ROOT / ".buildkite/merged-release.yml",
)
KEY = re.compile(r"^\s+key:\s*(\S+)\s*$", re.MULTILINE)


def step_keys(path: Path) -> list[str]:
    return KEY.findall(path.read_text(encoding="utf-8"))


class ReleasePipelineKeyTests(unittest.TestCase):
    def test_step_keys_do_not_collide_across_uploads(self):
        seen: dict[str, Path] = {}
        for path in PIPELINES:
            for key in step_keys(path):
                self.assertNotIn(
                    key,
                    seen,
                    f"step key {key!r} is defined in both {seen.get(key)} and {path}",
                )
                seen[key] = path


if __name__ == "__main__":
    unittest.main()
