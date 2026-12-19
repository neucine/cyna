"""Compare Cyna hover, linked DWARF, LLDB, DAP and optimized output for composites."""

import argparse
import json
import re
import shutil
import signal
import subprocess
import tempfile
from pathlib import Path

from check_debugger_baseline import ROOT, require, run
from check_debugger_stepping import Adapter, replay, timeout


SOURCE = "composites.cy"
STOPS = {76: set(), 42: {"seed", "point"}, 72: {
    "seed", "point", "packed_header", "color", "value", "maybe", "none_value",
    "text", "fixed", "view", "dense", "sparse", "total", "borrow",
    "deferred_owned", "parsed", "loaded", "moved",
}}


def expand(client, item):
    require(item.get("variablesReference", 0) > 0, item)
    children = client.wait(client.send(
        "variables", variablesReference=item["variablesReference"]))["variables"]
    return {child["name"]: child for child in children}


def hover(compiler, source):
    text = source.read_text()
    with subprocess.Popen([compiler, "lsp"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE) as process:
        client = Adapter(process)

        def rpc(method, params, request=False):
            message = dict(jsonrpc="2.0", method=method, params=params)
            if request:
                client.sequence += 1
                message["id"] = client.sequence
            client.write(message)
            if request:
                return client.wait(client.sequence)

        rpc("initialize", {"capabilities": {}}, True)
        rpc("initialized", {})
        document = {"uri": source.as_uri()}
        rpc("textDocument/didOpen", dict(
            textDocument=dict(document, version=1, languageId="cyna", text=text)))
        expected = {
            (41, "point"): "Point",
            (43, "packed_header"): "Header",
            (44, "color"): "Color",
            (45, "value"): "Value",
            (46, "maybe"): "?i32",
            (48, "text"): "string",
            (50, "view"): "[]const i32",
            (51, "dense"): "[:]i32",
            (52, "sparse"): "[;]i32",
            (63, "parsed"): "i32!Fault",
        }
        for (line, name), type_name in expected.items():
            match = re.search(rf"\b{name}\b", text.splitlines()[line - 1])
            require(match, (line, name))
            position = dict(line=line - 1, character=match.start())
            result = rpc("textDocument/hover", dict(
                textDocument=document, position=position), True)
            require(result and result["range"]["start"] == position and
                    f"{name}: {type_name}" in result["contents"]["value"],
                    (line, name, result))
        require(source.read_text() == text, "Editor changes reached disk")
        rpc("shutdown", {}, True)
        rpc("exit", {})
        process.stdin.close()
        require(process.wait(timeout=5) == 0, "Language server did not exit")


def check_dwarf(app):
    info = run("dwarfdump", "--debug-info", app.with_suffix(".dSYM"))
    for name in ("Point", "Header", "Color", "Value", "?i32", "i32!Fault",
                 "string", "[]i32", "[:]i32", "[;]i32", "Fault"):
        require(re.search(rf'DW_AT_name\s+\("{re.escape(name)}"\)', info),
                f"Missing {name} in linked DWARF")
    result = re.search(
        r'DW_AT_name\s+\("i32!Fault"\)\s*\n\s*DW_AT_byte_size\s+\(0x20\)'
        r'.*?\n0x[0-9a-f]+:\s+NULL', info, re.S)
    require(result, "Result size does not include hidden trace storage")
    require('DW_AT_name\t("__trace")' not in result.group(0) and
            'DW_AT_name\t("trace")' not in result.group(0),
            "Hidden result trace storage leaked into DWARF members")
    require(re.search(
        r'DW_AT_name\s+\("kind"\)\s*\n\s*DW_AT_type[^\n]*\n\s*'
        r'DW_AT_bit_size\s+\(0x08\)\s*\n\s*DW_AT_data_bit_offset\s+\(0x00\)', info),
        "Packed kind bitfield metadata missing")
    require(re.search(
        r'DW_AT_name\s+\("mode"\)\s*\n\s*DW_AT_type[^\n]*\n\s*'
        r'DW_AT_bit_size\s+\(0x10\)\s*\n\s*DW_AT_data_bit_offset\s+\(0x08\)', info),
        "Packed mode bitfield metadata missing")
    require(re.search(
        r'DW_AT_name\s+\("green"\)\s*\n\s*DW_AT_const_value\s+\(1\)', info),
        "Enum Color.green metadata missing")
    require(re.search(r'DW_AT_name\s+\("Value\.tag"\)', info),
            "Union tag enum metadata missing")
    require(re.search(r'DW_AT_name\s+\("\?i32\.state"\)', info),
            "Optional tag enum metadata missing")


def check_lldb(app):
    commands = [
        f"breakpoint set -f {SOURCE} -l 42",
        f"breakpoint set -f {SOURCE} -l 72",
        "run",
        "frame variable",
        "expression -- point.x",
        "continue",
        "frame variable",
        "expression -- value.amount",
        "expression -- borrow",
        "continue",
    ]
    log = run("lldb", "--no-lldbinit", "--batch",
              *(arg for command in commands for arg in ("-o", command)), app)
    stops = log.split("stop reason = breakpoint ")[1:]
    require(len(stops) == 2 and "exited with status = 42" in log, log)
    require(f"{SOURCE}:42:" in stops[0] and re.search(r"\(int\) \$\d+ = 5", stops[0]), stops[0])
    require("(Point) point = {" in stops[0] and "x = 5" in stops[0] and "y = 41" in stops[0], stops[0])

    stop = stops[1]
    require(f"{SOURCE}:72:" in stop, stop)
    require("__trace" not in stop, stop)
    for needle in (
        "(Point) point = {",
        "x = 6",
        "y = 41",
        "(Color) color = green",
        "(Value) value = (state = amount, amount = 9)",
        "(?i32) maybe = (state = some, some = 9)",
        "(?i32) none_value = (state = none, some = 0)",
        "(int) total = 6",
        "(i32!Fault) parsed = (state = ok, ok = 36, err = bad)",
        "(int) loaded = 36",
        "([:]u8) deferred_owned = <variable not available>",
        "([:]u8) moved = <variable not available>",
    ):
        require(needle in stop, (needle, stop))
    require(re.search(r"\(Header\) packed_header = \(kind = .*?, mode = 513\)", stop), stop)
    require(re.search(r'\(string\) text = \(bytes = "[^"]*", len = 4\)', stop), stop)
    require(re.search(r"\(int\[3\]\) fixed = \(\[0\] = 1, \[1\] = 2, \[2\] = 3\)", stop), stop)
    require(re.search(r"\(\[\]i32\) view = \{\s+ptr = 0x[0-9a-f]+\s+len = 3\s+\}", stop), stop)
    require(re.search(
        r"\(\[:\]i32\) dense = \{\s+data = 0x[0-9a-f]+\s+len = 2\s+capacity = 4\s+\}", stop), stop)
    require(re.search(
        r"\(\[;\]i32\) sparse = \{\s+data = 0x[0-9a-f]+\s+occupied = 0x[0-9a-f]+.*"
        r"\s+len = 1\s+capacity = 4\s+\}", stop), stop)
    require(re.search(r"\(int \*\) borrow = 0x[0-9a-f]+", stop), stop)
    require(re.search(r"\(int\) \$\d+ = 9", stop), stop)
    require(re.search(r"\(int \*\) \$\d+ = 0x", stop), stop)


def inspect_variables(client, frames, line):
    frame = frames[0]["id"]
    scopes = client.wait(client.send("scopes", frameId=frame))["scopes"]
    locals_scope = next(scope for scope in scopes if scope["name"] == "Locals")
    variables = client.wait(client.send(
        "variables", variablesReference=locals_scope["variablesReference"]))["variables"]
    by_name = {item["name"]: item for item in variables}
    require(set(by_name) == STOPS[line], (line, variables))

    if line == 76:
        return
    if line == 42:
        point = expand(client, by_name["point"])
        require(point["x"]["value"] == "5" and point["y"]["value"] == "41", point)
        return

    require(by_name["seed"]["value"] == "5", by_name["seed"])
    require(by_name["parsed"]["type"] == "i32!Fault", by_name["parsed"])
    parsed = expand(client, by_name["parsed"])
    require(set(parsed) == {"state", "ok", "err"}, parsed)
    require(parsed["state"]["value"] == "ok" and parsed["ok"]["value"] == "36", parsed)
    require(by_name["color"]["type"] == "Color" and by_name["color"]["value"] == "green", by_name["color"])
    require(by_name["total"]["value"] == "6" and by_name["loaded"]["value"] == "36", by_name)
    for name in ("deferred_owned", "moved"):
        require("not available" in by_name[name]["value"], by_name[name])

    point = expand(client, by_name["point"])
    require(point["x"]["value"] == "6" and point["y"]["value"] == "41", point)
    header = expand(client, by_name["packed_header"])
    require(header["mode"]["value"] == "513", header)
    value = expand(client, by_name["value"])
    require(value["state"]["value"] == "amount" and value["amount"]["value"] == "9", value)
    maybe = expand(client, by_name["maybe"])
    require(maybe["state"]["value"] == "some" and maybe["some"]["value"] == "9", maybe)
    none_value = expand(client, by_name["none_value"])
    require(none_value["state"]["value"] == "none", none_value)
    text = expand(client, by_name["text"])
    require(text["len"]["value"] == "4" and "cyna" in text["bytes"]["value"], text)
    fixed = expand(client, by_name["fixed"])
    require([fixed["[0]"]["value"], fixed["[1]"]["value"], fixed["[2]"]["value"]] == ["1", "2", "3"], fixed)
    view = expand(client, by_name["view"])
    require(view["ptr"]["value"].startswith("0x") and view["len"]["value"] == "3", view)
    dense = expand(client, by_name["dense"])
    require(dense["data"]["value"].startswith("0x") and dense["len"]["value"] == "2"
            and dense["capacity"]["value"] == "4", dense)
    sparse = expand(client, by_name["sparse"])
    require(sparse["data"]["value"].startswith("0x") and sparse["occupied"]["value"].startswith("0x")
            and sparse["len"]["value"] == "1" and sparse["capacity"]["value"] == "4", sparse)
    borrow = expand(client, by_name["borrow"])
    require(borrow["*borrow"]["value"] == "6", borrow)


def check_optimized(compiler, root, app):
    (root / "cyna.toml").write_text(f'entry = "{SOURCE}"\n[build]\nopt = "release"\n')
    run(compiler, "build", root, "--output", root / "release", "--emit-llvm")
    release = (root / "release.ll").read_text()
    require("isOptimized: true" in release, "Optimized module not marked optimized")
    for marker in ("#dbg_value", "DILocalVariable", "DICompositeType"):
        require(marker not in release, f"Unexpected {marker} in optimized IR")
    run(compiler, "build", root, "--output", root / "release")
    require(run(root / "release", expected=42) == "", "Optimized executable did not exit 42")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    compiler = parser.parse_args().compiler.resolve()
    signal.signal(signal.SIGALRM, timeout)
    adapter = run("xcrun", "-f", "lldb-dap").strip()
    with tempfile.TemporaryDirectory(prefix="cyna-composites-") as directory:
        root = Path(directory).resolve()
        source = root / SOURCE
        shutil.copy(ROOT / "test/native/debugger" / SOURCE, source)
        (root / "cyna.toml").write_text(f'entry = "{SOURCE}"\n')
        app = root / "app"
        for cached in (False, True):
            if cached:
                app.unlink()
                shutil.rmtree(app.with_suffix(".dSYM"))
            log = run(compiler, "build", root, "--output", app, "--verbose")
            require(("reusing cached native build" in log) == cached, log)
            require("invalid debug info" not in log and "ignoring invalid" not in log, log)
            require((root / "app.dSYM/Contents/Resources/DWARF/app").is_file(), log)
            check_dwarf(app)
            check_lldb(app)
            with subprocess.Popen([adapter], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as process:
                try:
                    steps = [
                        ("run", "main", SOURCE, 76),
                        ("continue", "inspect", SOURCE, 42),
                        ("continue", "inspect", SOURCE, 72),
                    ]
                    replay(Adapter(process), app, SOURCE, [76, 42, 72], steps, inspect_variables)
                    process.stdin.close()
                    require(process.wait(timeout=5) == 0, "Debug adapter did not exit")
                finally:
                    signal.alarm(0)
                    if process.poll() is None:
                        process.kill()
            print(f"cached={cached}: verified composite types, ownership transfer, defer, joins and DAP children")
        hover(compiler, source)
        print("LSP hover reports composite types without writing editor buffers to disk")
        run(compiler, "build", root, "--output", root / "emitted", "--emit-llvm")
        emitted = (root / "emitted.ll").read_text()
        require('name: "i32!Fault"' in emitted, "Result type description missing")
        require('name: "resolving"' not in emitted, "Unresolved debug type placeholder")
        require("poison" in emitted, "Moved bindings lack unavailable records")
        check_optimized(compiler, root, app)
        print("optimized build omits variable metadata and still exits 42")


if __name__ == "__main__":
    main()
