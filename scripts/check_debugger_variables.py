"""Compare Cyna hover, linked DWARF, LLDB and DAP on a scalar fixture."""

import argparse
import re
import shutil
import signal
import subprocess
import tempfile
from pathlib import Path

from check_debugger_baseline import ROOT, require, run
from check_debugger_stepping import Adapter, replay, timeout


PARAMS = {"seed": "32", "enabled": "true"}
STOPS = {
    2: PARAMS,
    4: dict(PARAMS, offset="2", total="32"),
    9: dict(PARAMS, offset="7", total="32", delta="8"),
    13: dict(PARAMS, offset="2", total="40"),
    22: {"result": "42", "count": "23", "ratio": "1.5"},
}
TYPES = dict(seed="i32", enabled="bool", offset="i32", total="i32", delta="i32",
             result="i32", count="u32", ratio="f64")
COMPOSITES = {9: {"loaded"}}


def hover(client, source):
    document = {"uri": source.as_uri()}
    text = source.read_text()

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
    rpc("textDocument/didOpen", dict(textDocument=dict(document, version=1, languageId="cyna", text=text)))
    for line, name in [(3, "seed"), (4, "enabled"), (8, "offset"), (9, "total"),
                       (9, "delta"), (13, "offset"), (20, "count"), (21, "ratio"), (22, "result")]:
        matches = list(re.finditer(rf"\b{name}\b", text.splitlines()[line - 1]))
        require(matches, (line, name))
        for match in matches:
            position = dict(line=line - 1, character=match.start())
            result = rpc("textDocument/hover", dict(textDocument=document, position=position), True)
            require(result and result["range"]["start"] == position and
                    f"{name}: {TYPES[name]}" in result["contents"]["value"], (position, result))
    edited = text.replace("i32", "i64").replace("main(): i64", "main(): i32").replace(
        "return result;", "return result as i32;")
    rpc("textDocument/didChange", dict(textDocument=dict(document, version=2), contentChanges=[dict(text=edited)]))
    result = rpc("textDocument/hover", dict(textDocument=document, position=dict(line=8, character=16)), True)
    require(result and "total: i64" in result["contents"]["value"], result)
    require(source.read_text() == text, "Editor changes reached disk")
    rpc("shutdown", {}, True)
    rpc("exit", {})


def check_lldb(app, source):
    info = run("dwarfdump", "--debug-info", app.with_suffix(".dSYM"))
    records = re.split(r"(?m)^0x[0-9a-f]+:", info)
    for name, scalar in TYPES.items():
        entries = [record for record in records if re.search(rf'DW_AT_name\s+\("{name}"\)', record)
                   and re.search(rf'DW_AT_type\s+\([^)]*"{scalar}"\)', record)]
        require(len(entries) == (2 if name == "offset" else 1), (name, entries))
        if name == "offset":
            require({int(re.search(r"DW_AT_decl_line\s+\((\d+)\)", entry)[1]) for entry in entries} == {2, 7}, entries)
    commands = [f"breakpoint set -f {source.name} -l {line}" for line in STOPS]
    for line, values in STOPS.items():
        commands.extend(["run" if line == 2 else "continue", "frame variable"])
        commands.extend(f"expression -- {name}" for name in values)
    commands.append("continue")
    log = run("lldb", "-x", "-b", *(arg for command in commands for arg in ("-o", command)), app)
    stops = log.split("stop reason = breakpoint ")[1:]
    require(len(stops) == len(STOPS) and "exited with status = 42" in log, log)
    for stop, (line, values) in zip(stops, STOPS.items()):
        require(f"{source.name}:{line}:" in stop, stop)
        variables = re.findall(r"^\([^)]+\) (\w+) = (\S+)", stop, re.M)
        expected_names = set(values) | COMPOSITES.get(line, set())
        require({name for name, value in variables} == expected_names, stop)
        for name, value in values.items():
            require((name, value) in variables, stop)
        if line == 9:
            require("(Value) loaded = (state = amount, amount = 7)" in stop, stop)
        results = re.findall(r"^\([^)]+\) \$\d+ = (\S+)", stop, re.M)
        require(results == list(values.values()), stop)


def inspect_variables(client, frames, line):
    frame = frames[0]["id"]
    scopes = client.wait(client.send("scopes", frameId=frame))["scopes"]
    locals_scope = next(scope for scope in scopes if scope["name"] == "Locals")
    variables = client.wait(client.send("variables", variablesReference=locals_scope["variablesReference"]))["variables"]
    expected = STOPS[line]
    composites = COMPOSITES.get(line, set())
    require({item["evaluateName"] for item in variables} == set(expected) | composites, variables)
    for name, value in expected.items():
        require(any(item["evaluateName"] == name and item["value"] == value for item in variables), (line, variables))
        result = client.wait(client.send("evaluate", frameId=frame, expression=name, context="watch"))
        require(result["result"] == value, (line, name, result))
    for name in composites:
        require(any(item["evaluateName"] == name and item["type"] == "Value"
                    and item["variablesReference"] > 0 for item in variables), (line, variables))


def session(command, action):
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as process:
        try:
            action(Adapter(process))
            process.stdin.close()
            require(process.wait(timeout=5) == 0, command)
        finally:
            signal.alarm(0)
            if process.poll() is None:
                process.kill()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    compiler = parser.parse_args().compiler.resolve()
    signal.signal(signal.SIGALRM, timeout)
    with tempfile.TemporaryDirectory(prefix="cyna-vars-") as directory:
        root = Path(directory).resolve()
        source = root / "variables.cy"
        shutil.copy(ROOT / "test/native/debugger/variables.cy", source)
        app = root / "app"
        steps = [("run" if line == 2 else "continue", "main" if line == 22 else "compute",
                  source.name, line) for line in STOPS]
        adapter = run("xcrun", "-f", "lldb-dap").strip()
        for cached in (False, True):
            if cached:
                app.unlink()
                shutil.rmtree(app.with_suffix(".dSYM"))
            log = run(compiler, "build", source, "--output", app, "--verbose")
            require(("reusing cached native build" in log) == cached, log)
            require("invalid debug info" not in log and "ignoring invalid" not in log, log)
            check_lldb(app, source)
            session([adapter], lambda client: replay(client, app, source.name, list(STOPS), steps, inspect_variables))
            if not cached:
                session([compiler, "lsp"], lambda client: hover(client, source))
            print(f"cached={cached}: verified scalar types, parameters, shadowing, assignment and scope exits")
        (root / "cyna.toml").write_text('entry = "variables.cy"\n[build]\nopt = "release"\n')
        run(compiler, "build", root, "--output", root / "release", "--emit-llvm")
        release = (root / "release.ll").read_text()
        require("isOptimized: true" in release and "#dbg_declare" not in release
                and "!DILocalVariable" not in release, "Unexpected optimized variable metadata")


if __name__ == "__main__":
    main()
