"""Check compiler-owned debug manifests against real native artifacts."""

import argparse
import hashlib
import json
import os
import platform
import re
import shutil
import tempfile
from pathlib import Path

from check_debugger_baseline import ROOT, require, run


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def compiler_identity(compiler):
    output = run(compiler, "version", "--verbose")
    match = re.search(r"^compiler-build: ([0-9a-f]+)$", output, re.MULTILINE)
    require(match is not None, f"Missing compiler identity: {output}")
    return match.group(1)


def symbols_uuid(program):
    output = run("dwarfdump", "--uuid", program, program.with_suffix(".dSYM"))
    ids = re.findall(r"UUID: ([0-9A-Fa-f-]+)", output)
    require(len(ids) == 2 and ids[0].lower() == ids[1].lower(), output)
    return ids[0].lower()


def write_project(root):
    (root / "cyna.toml").write_text(
        'entry = "main.cy"\n'
        "[build]\n"
        'opt = "debug"\n'
        "[c]\n"
        'sources = ["native.c"]\n'
    )
    (root / "main.cy").write_text(
        'import .helper;\n'
        'extern c("cyna_manifest_seed") fn cyna_manifest_seed(): c_int;\n'
        "fn main(): i32 { return helper.answer() + cyna_manifest_seed() as i32; }\n"
    )
    (root / "helper.cy").write_text("pub fn answer(): i32 { return 41; }\n")
    (root / "native.c").write_text(
        '#include "native.h"\n'
        "int cyna_manifest_seed(void) { return CYNA_MANIFEST_SEED; }\n"
    )
    (root / "native.h").write_text("#define CYNA_MANIFEST_SEED 1\n")


def inspect_manifest(compiler, root, program):
    manifest_path = Path(f"{program}.cyna-debug.json")
    require(manifest_path.is_file(), "Build did not write a debug manifest")
    manifest = json.loads(manifest_path.read_text())
    require(manifest.get("schema") == "cyna-debug-manifest-v1", manifest)
    require(manifest.get("version") == 1, manifest)
    require(manifest["compiler"]["identity"] == compiler_identity(compiler), manifest["compiler"])
    require(manifest["build"]["profile"] == "debug", manifest["build"])
    require(manifest["build"]["debug_info"] is True, manifest["build"])
    require(manifest["build"]["output_kind"] == "exe", manifest["build"])
    paths = manifest.get("paths", {})
    require(paths.get("root") == str(root), manifest.get("paths"))
    require(paths.get("executable") == str(program.relative_to(root)), manifest.get("paths"))
    require(paths.get("path_remaps") == [{"from": str(root), "to": "."}], manifest.get("paths"))

    inputs = {item["path"]: item for item in manifest["inputs"]}
    for expected in (
        root / "main.cy",
        root / "helper.cy",
        root / "native.c",
        root / "native.h",
        root / "cyna.toml",
    ):
        key = str(expected.resolve())
        require(key in inputs, f"Missing manifest input {expected}")
        require(inputs[key]["sha256"] == digest(expected), f"Hash mismatch for {expected}")
    require(inputs[str((root / "native.h").resolve())]["kind"] == "c-header",
            "C header was not recorded as a compiler input")
    for item in manifest["inputs"]:
        require(Path(item["path"]).is_file(), f"Manifest input missing: {item['path']}")
        require(item["sha256"] == digest(item["path"]), f"Manifest input hash mismatch: {item['path']}")
        try:
            relative = str(Path(item["path"]).relative_to(root))
        except ValueError:
            relative = None
        require(item.get("relative") == relative,
                f"Manifest relative path mismatch: {item['path']} -> {item.get('relative')}")

    executable = manifest["artifacts"]["executable"]
    require(executable["sha256"] == digest(program), "Executable hash mismatch")
    require(executable["debug_id"] is not None, "Missing executable debug identity")

    if platform.system() == "Darwin":
        dsym = manifest["artifacts"].get("dsym")
        require(dsym is not None, "Missing dSYM artifact record")
        dwarf = Path(f"{program}.dSYM/Contents/Resources/DWARF/{program.name}")
        plist = Path(f"{program}.dSYM/Contents/Info.plist")
        require(dsym["dwarf_sha256"] == digest(dwarf), "dSYM hash mismatch")
        require(dsym["plist_sha256"] == digest(plist), "dSYM plist hash mismatch")
        identity = symbols_uuid(program)
        require(executable["debug_id"].lower() == identity, "Executable UUID mismatch")
        require(dsym["debug_id"].lower() == identity, "dSYM UUID mismatch")
    return manifest_path, manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    args = parser.parse_args()
    compiler = args.compiler.resolve()
    with tempfile.TemporaryDirectory(prefix="cyna-debug-manifest-") as directory:
        root = (Path(directory) / "project").resolve()
        root.mkdir()
        write_project(root)
        program = root / "app"
        run(compiler, "build", root, "--output", program, "--verbose")
        manifest_path, manifest = inspect_manifest(compiler, root, program)
        print("verified compiler, source, native and artifact identity")

        manifest_path.unlink()
        cached_log = run(compiler, "build", root, "--output", program, "--verbose")
        require("reusing cached module" in cached_log, cached_log)
        cached_path, cached = inspect_manifest(compiler, root, program)
        require(cached_path == manifest_path, "Cached build changed manifest path")
        print("verified cached rebuild rewrites the manifest for the current artifacts")

        helper = root / "helper.cy"
        stat = helper.stat()
        helper.write_text("pub fn answer(): i32 { return 42; }\n")
        os.utime(helper, ns=(stat.st_atime_ns, stat.st_mtime_ns))
        run(compiler, "build", root, "--output", program, "--verbose")
        changed_path, changed = inspect_manifest(compiler, root, program)
        changed_inputs = {item["path"]: item["sha256"] for item in changed["inputs"]}
        require(changed_inputs[str(helper)] !=
                {item["path"]: item["sha256"] for item in manifest["inputs"]}[str(helper)],
                "Same-size edit with restored timestamp did not reach the manifest")
        print("verified content hashing catches timestamp-preserving edits")

        header = root / "native.h"
        stat = header.stat()
        header.write_text("#define CYNA_MANIFEST_SEED 2\n")
        os.utime(header, ns=(stat.st_atime_ns, stat.st_mtime_ns))
        run(compiler, "build", root, "--output", program, "--verbose")
        _, header_changed = inspect_manifest(compiler, root, program)
        header_inputs = {item["path"]: item["sha256"] for item in header_changed["inputs"]}
        require(header_inputs[str(header)] != changed_inputs[str(header)],
                "Header edit with restored timestamp did not reach the manifest")
        print("verified C header tracking reaches the manifest")

        original_root = root
        root = (Path(directory) / "relocated").resolve()
        original_root.rename(root)
        relocated_program = root / "app"
        identity = compiler_identity(compiler)
        node_check = (
            "const { validateBuild } = require(process.argv[1]);"
            "(async () => { const verified = await validateBuild(process.argv[2], {"
            "compilerIdentity: process.argv[3], requireSymbols: true"
            "}); console.log(JSON.stringify({root: verified.root, sourceMap: verified.sourceMap})); })()"
            ".catch(error => { console.error(error.message); process.exit(1); });"
        )
        relocated = json.loads(run("node", "-e", node_check,
                                   str(ROOT / "tools/cyna-vscode/debug.js"),
                                   str(relocated_program), identity))
        require(relocated["root"] == str(root), relocated)
        require(relocated["sourceMap"] == [[str(original_root), str(root)]], relocated)
        print("verified relocated manifest inputs, symbols, root and source map")

        (root / "cyna.toml").write_text(
            'entry = "main.cy"\n'
            "[build]\n"
            'opt = "release"\n'
            "[c]\n"
            'sources = ["native.c"]\n'
        )
        release = root / "release"
        run(compiler, "build", root, "--output", release)
        require(not Path(f"{release}.cyna-debug.json").exists(), "Lean release wrote a debug manifest")
        require(not Path(f"{release}.dSYM").exists(), "Lean release wrote a dSYM")
        print("verified lean release remains free of debug manifests")


if __name__ == "__main__":
    main()
