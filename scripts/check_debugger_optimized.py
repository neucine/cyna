"""Check optimized Cyna debug information through LLDB and lldb-dap."""

import argparse
import re
import shutil
import signal
import subprocess
import tempfile
from pathlib import Path

from check_debugger_baseline import ROOT, require, run
from check_debugger_stepping import Adapter, replay, timeout


SOURCE = "optimized.cy"
BREAK_LINES = [16, 20, 28]
SEED_DEPTH_TOTAL = [
    ("41", "3", "41"),
    ("44", "2", "44"),
    ("46", "1", "46"),
]
RETURN_TOTALS = ["47", "48", "50", "53"]


def write_sources(root):
    shutil.copy(ROOT / "test/native/debugger" / SOURCE, root / SOURCE)
    (root / "seed.c").write_text(
        "int cyna_opt_seed(void) { return 41; }\n"
        "int cyna_opt_observe(int value) { return value - 19; }\n"
    )


def write_manifest(root, debug_info):
    debug_line = "debug_info = true\n" if debug_info else ""
    (root / "cyna.toml").write_text(
        f'entry = "{SOURCE}"\n'
        "[build]\n"
        'opt = "release"\n'
        f"{debug_line}"
        "[c]\n"
        'sources = ["seed.c"]\n'
    )


def check_dwarf(app):
    identities = run("dwarfdump", "--uuid", app, app.with_suffix(".dSYM"))
    uuids = re.findall(r"UUID: ([0-9A-Fa-f-]+)", identities)
    require(len(uuids) == 2 and uuids[0] == uuids[1], "Missing or mismatched debug UUID")
    info = run("dwarfdump", "--debug-info", app.with_suffix(".dSYM"))
    require("DW_AT_APPLE_optimized" in info and "(true)" in info, "Optimized flag missing")
    for name in ("Point", "accumulate", "total", "child", "point"):
        require(re.search(rf'DW_AT_name\s+\("{name}"\)', info), f"Missing {name} in DWARF")


def check_lldb(app):
    commands = [f"breakpoint set -f {SOURCE} -l {line}" for line in BREAK_LINES]
    commands.append("run")
    for _ in range(3 + len(RETURN_TOTALS) + 1):
        commands.extend(["frame variable", "continue"])
    log = run(
        "lldb", "--no-lldbinit", "--batch",
        *(arg for command in commands for arg in ("-o", command)),
        app,
    )
    stops = log.split("stop reason = breakpoint ")[1:]
    require(len(stops) == 8 and "exited with status = 42" in log, log)

    for stop, (seed, depth, total) in zip(stops[:3], SEED_DEPTH_TOTAL):
        require(f"{SOURCE}:16:" in stop, stop)
        require(f"(int) seed = {seed}" in stop, stop)
        require(f"(int) depth = {depth}" in stop, stop)
        require(f"(int) total = {total}" in stop, stop)

    for stop, total in zip(stops[3:7], RETURN_TOTALS):
        require(f"{SOURCE}:20:" in stop, stop)
        require(f"(int) total = {total}" in stop, stop)
        require(re.search(r"\(int\) seed = <.*(?:not available|could not evaluate).*>", stop), stop)

    final = stops[7]
    require(f"{SOURCE}:28:" in final, final)
    require(re.search(r"\(Point\) point = \{\s*x = 54\s*y = 7\s*\}", final), final)
    owned = re.search(r"\(\[:\]u8\) owned = (.+)", final)
    require(owned is None or "not available" in owned[1], final)


def inspect_dap(client, frames, line):
    frame = frames[0]["id"]
    scopes = client.wait(client.send("scopes", frameId=frame))["scopes"]
    locals_scope = next(scope for scope in scopes if scope["name"] == "Locals")
    variables = client.wait(client.send(
        "variables", variablesReference=locals_scope["variablesReference"]))["variables"]
    by_name = {item["name"]: item for item in variables}
    record = {
        "line": line,
        "values": {name: item["value"] for name, item in by_name.items()},
        "point": None,
        "owned": by_name.get("owned", {}).get("value"),
    }
    if "point" in by_name:
        point = by_name["point"]
        if point.get("variablesReference", 0) > 0:
            children = client.wait(client.send(
                "variables", variablesReference=point["variablesReference"]))["variables"]
            record["point"] = {child["name"]: child["value"] for child in children}
    if line == 28:
        evaluated = client.wait(client.send(
            "evaluate", frameId=frame, expression="point.x", context="watch"))
        record["point.x"] = evaluated["result"]
    inspect_dap.records.append(record)


def check_dap(adapter, app):
    inspect_dap.records = []
    steps = [("run", "accumulate", SOURCE, 16)]
    steps += [("continue", "accumulate", SOURCE, 16)] * 2
    steps += [("continue", "accumulate", SOURCE, 20)] * len(RETURN_TOTALS)
    steps += [("continue", "inspect", SOURCE, 28)]
    with subprocess.Popen([adapter], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as process:
        try:
            replay(
                Adapter(process),
                app,
                SOURCE,
                BREAK_LINES,
                steps,
                inspect_dap,
                allow_optimized=True,
            )
            process.stdin.close()
            require(process.wait(timeout=5) == 0, "Debug adapter did not exit")
        finally:
            signal.alarm(0)
            if process.poll() is None:
                process.kill()

    records = inspect_dap.records
    require(len(records) == 8, records)
    for record, (seed, depth, total) in zip(records[:3], SEED_DEPTH_TOTAL):
        require(record["line"] == 16, record)
        require(record["values"].get("seed") == seed, record)
        require(record["values"].get("depth") == depth, record)
        require(record["values"].get("total") == total, record)
    for record, total in zip(records[3:7], RETURN_TOTALS):
        require(record["line"] == 20, record)
        require(record["values"].get("depth") == str(RETURN_TOTALS.index(total)), record)
        require(record["values"].get("total") == total, record)
        seed = record["values"].get("seed", "")
        require("not available" in seed, record)
    final = records[7]
    require(final["line"] == 28 and final["point"] == {"x": "54", "y": "7"}, final)
    require(final.get("point.x") == "54", final)
    owned = final["owned"]
    require(owned is None or "not available" in owned, final)


def check_metadata(compiler, root):
    log = run(compiler, "build", root, "--output", root / "debug", "--emit-llvm", "--verbose")
    require("isOptimized: true" in (root / "debug.ll").read_text(), "Optimized flag missing")
    require("#dbg_declare" in (root / "debug.ll").read_text(), "Missing declare records")


def check_release_without_debug(compiler, root):
    write_manifest(root, False)
    run(compiler, "build", root, "--output", root / "release", "--emit-llvm")
    release_ir = (root / "release.ll").read_text()
    require("isOptimized: true" in release_ir, "Optimized flag missing")
    for marker in ("#dbg_declare", "#dbg_value", "DILocalVariable", "DICompositeType"):
        require(marker not in release_ir, f"Unexpected {marker} in lean release")
    run(compiler, "build", root, "--output", root / "release")
    require(not (root / "release.dSYM").exists(), "Lean release wrote a dSYM")
    require(run(root / "release", expected=42) == "", "Lean release did not exit 42")


def check_cli_debug_info(compiler, root):
    run(compiler, "build", root, "--debug-info", "--output", root / "flagged", "--emit-llvm")
    flagged_ir = (root / "flagged.ll").read_text()
    require("isOptimized: true" in flagged_ir, "Flagged build lost optimization")
    require("#dbg_declare" in flagged_ir and "DILocalVariable" in flagged_ir,
            "Flagged build lost variable metadata")
    run(compiler, "build", root, "--debug-info", "--output", root / "flagged")
    require((root / "flagged.dSYM").is_dir(), "Flagged build did not write a dSYM")
    require(run(root / "flagged", expected=42) == "", "Flagged build did not exit 42")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    compiler = parser.parse_args().compiler.resolve()
    signal.signal(signal.SIGALRM, timeout)
    adapter = run("xcrun", "-f", "lldb-dap").strip()
    with tempfile.TemporaryDirectory(prefix="cyna-optimized-debug-") as directory:
        root = Path(directory).resolve()
        write_sources(root)
        write_manifest(root, True)
        app = root / "app"
        for cached in (False, True):
            if cached:
                app.unlink()
                shutil.rmtree(app.with_suffix(".dSYM"))
            log = run(compiler, "build", root, "--output", app, "--verbose")
            expected_objects = "0 compiled, 1 reused" if cached else "1 compiled, 0 reused"
            require(expected_objects in log, log)
            require("invalid debug info" not in log and "ignoring invalid" not in log, log)
            require((root / "app.dSYM/Contents/Resources/DWARF/app").is_file(), log)
            check_dwarf(app)
            check_lldb(app)
            check_dap(adapter, app)
            print(f"cached={cached}: verified optimized values, recursion, fields and unavailable moves")
        check_metadata(compiler, root)
        check_release_without_debug(compiler, root)
        check_cli_debug_info(compiler, root)
        print("verified release metadata gating and --debug-info override")


if __name__ == "__main__":
    main()
