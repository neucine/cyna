#!/usr/bin/env python3
"""Read the pinned LLVM bundle version from src/build/model.zig."""

import pathlib
import re


root = pathlib.Path(__file__).resolve().parents[2]
model = (root / "src/build/model.zig").read_text(encoding="utf-8")
match = re.search(r'\.id = "llvm",\s*\.version = "([^"]+)"', model, re.S)
if match is None:
    raise SystemExit("could not read the LLVM bundle version from model.zig")
print(match.group(1))
