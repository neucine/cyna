import unittest
from pathlib import Path

import macho_relocation


class PlaceholderTests(unittest.TestCase):
    def test_expands_homebrew_prefix(self):
        path = macho_relocation.expand_placeholder(
            "@@HOMEBREW_PREFIX@@/opt/z3/lib/libz3.5.5.dylib",
            Path("/opt/homebrew"),
        )
        self.assertEqual(path, Path("/opt/homebrew/opt/z3/lib/libz3.5.5.dylib"))

    def test_expands_cellar_placeholder(self):
        path = macho_relocation.expand_placeholder(
            "@@HOMEBREW_CELLAR@@/z3/5.5.0/lib/libz3.dylib",
            Path("/opt/homebrew"),
        )
        self.assertEqual(path, Path("/opt/homebrew/Cellar/z3/5.5.0/lib/libz3.dylib"))

    def test_system_dependency_detection(self):
        self.assertTrue(macho_relocation.is_system_dependency("/usr/lib/libSystem.B.dylib"))
        self.assertTrue(macho_relocation.is_system_dependency("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation"))
        self.assertFalse(macho_relocation.is_system_dependency("@rpath/libLLVM.dylib"))
        self.assertFalse(macho_relocation.is_system_dependency("/opt/homebrew/opt/z3/lib/libz3.5.5.dylib"))


class OtoolParsingTests(unittest.TestCase):
    def test_parses_dependencies(self):
        output = """\
/tmp/clang:
\t@rpath/libclang-cpp.23.1.dylib (compatibility version 23.1.0, current version 23.1.0)
\t@rpath/libLLVM.23.1.dylib (compatibility version 1.0.0, current version 23.1.7)
\t/usr/lib/libc++.1.dylib (compatibility version 1.0.0, current version 2100.43.0)
"""
        self.assertEqual(
            macho_relocation.parse_otool_dependencies(output),
            [
                "@rpath/libclang-cpp.23.1.dylib",
                "@rpath/libLLVM.23.1.dylib",
                "/usr/lib/libc++.1.dylib",
            ],
        )

    def test_parses_identity(self):
        output = "/tmp/libLLVM.dylib:\n@rpath/libLLVM.dylib\n"
        self.assertEqual(macho_relocation.parse_otool_identity(output), "@rpath/libLLVM.dylib")
        self.assertIsNone(macho_relocation.parse_otool_identity("/tmp/clang:\n"))

    def test_parses_rpaths(self):
        output = """\
Load command 12
          cmd LC_RPATH
      cmdsize 32
         path @loader_path/../lib (offset 12)
"""
        self.assertEqual(macho_relocation.parse_otool_rpaths(output), ["@loader_path/../lib"])


if __name__ == "__main__":
    unittest.main()
