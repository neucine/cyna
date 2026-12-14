import pathlib
import re
import subprocess
import sys
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]


class LlvmVersionScriptTest(unittest.TestCase):
    def test_reports_model_version(self):
        model = (ROOT / "src/build/model.zig").read_text(encoding="utf-8")
        match = re.search(r'\.id = "llvm",\s*\.version = "([^"]+)"', model, re.S)
        self.assertIsNotNone(match)
        result = subprocess.run(
            [sys.executable, str(ROOT / ".buildkite/scripts/current-llvm-version.py")],
            check=True,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.stdout.strip(), match.group(1))


if __name__ == "__main__":
    unittest.main()
