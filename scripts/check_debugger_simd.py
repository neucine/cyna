"""Check vector and mask debug metadata through DWARF, LLDB and lldb-dap."""

import argparse
import re
import shutil
import signal
import subprocess
import tempfile
from pathlib import Path

from check_debugger_baseline import ROOT, require, run
from check_debugger_stepping import Adapter, replay, timeout


SOURCE = "simd.cy"
STOP = 10
LOCALS = {"seed", "ints", "lanes", "positive", "floats", "bytes", "tail"}


def check_dwarf(app):
    info = run("dwarfdump", "--debug-info", app.with_suffix(".dSYM"))
    require("DW_AT_GNU_vector" in info, "Missing vector flag in DWARF")
    require(re.search(r'DW_AT_name\s+\("mask<4>"\)\s*\n\s*DW_AT_byte_size\s+\(0x01\)', info),
            "Missing mask<4> size")
    require(re.search(r'DW_AT_name\s+\("mask<16>"\)\s*\n\s*DW_AT_byte_size\s+\(0x02\)', info),
            "Missing mask<16> size")
    require(re.search(
        r'DW_AT_name\s+\("lane3"\)\s*\n\s*DW_AT_type[^\n]*\n\s*'
        r'DW_AT_bit_size\s+\(0x01\)\s*\n\s*DW_AT_data_bit_offset\s+\(0x03\)', info),
        "Missing mask<4> bitfield metadata")
    require(re.search(
        r'DW_AT_name\s+\("lane15"\)\s*\n\s*DW_AT_type[^\n]*\n\s*'
        r'DW_AT_bit_size\s+\(0x01\)\s*\n\s*DW_AT_data_bit_offset\s+\(0x0f\)', info),
        "Missing mask<16> bitfield metadata")


def check_lldb(app):
    log = run("lldb", "--no-lldbinit", "--batch",
              "-o", f"breakpoint set -f {SOURCE} -l {STOP}",
              "-o", "run", "-o", "frame variable", app)
    require(f"{SOURCE}:{STOP}:" in log, log)
    for needle in (
        "(int[4]) ints = ([0] = 5, [1] = 6, [2] = 7, [3] = 8)",
        "(int __attribute__((ext_vector_type(4)))) lanes = (5, 6, 7, 8)",
        "(mask<4>) positive = (lane0 = true, lane1 = true, lane2 = true, lane3 = true)",
        "(float __attribute__((ext_vector_type(4)))) floats = (1.5, 1.5, 1.5, 1.5)",
    ):
        require(needle in log, (needle, log))
    tail = log.split("(mask<16>) tail = {", 1)[1].split("}", 1)[0]
    require(all(f"lane{lane} = true" in tail for lane in range(3)), tail)
    require(all(f"lane{lane} = false" in tail for lane in range(3, 16)), tail)
    require(log.count("0x07") >= 16, log)


def expand(client, item):
    require(item.get("variablesReference", 0) > 0, item)
    children = client.wait(client.send(
        "variables", variablesReference=item["variablesReference"]))["variables"]
    return {child["name"]: child for child in children}


def inspect_variables(client, frames, line):
    frame = frames[0]["id"]
    scopes = client.wait(client.send("scopes", frameId=frame))["scopes"]
    locals_scope = next(scope for scope in scopes if scope["name"] == "Locals")
    variables = client.wait(client.send(
        "variables", variablesReference=locals_scope["variablesReference"]))["variables"]
    by_name = {item["name"]: item for item in variables}
    require(set(by_name) == LOCALS, variables)
    lanes = expand(client, by_name["lanes"])
    require([lanes[f"[{lane}]"]["value"] for lane in range(4)] == ["5", "6", "7", "8"], lanes)
    floats = expand(client, by_name["floats"])
    require([floats[f"[{lane}]"]["value"] for lane in range(4)] == ["1.5"] * 4, floats)
    positive = expand(client, by_name["positive"])
    require([positive[f"lane{lane}"]["value"] for lane in range(4)] == ["true"] * 4, positive)
    tail = expand(client, by_name["tail"])
    require([tail[f"lane{lane}"]["value"] for lane in range(16)] == ["true"] * 3 + ["false"] * 13, tail)
    require(by_name["bytes"]["value"].count("0x07") == 16, by_name["bytes"])
    require(len(expand(client, by_name["bytes"])) == 16, by_name["bytes"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    compiler = parser.parse_args().compiler.resolve()
    signal.signal(signal.SIGALRM, timeout)
    adapter = run("xcrun", "-f", "lldb-dap").strip()
    with tempfile.TemporaryDirectory(prefix="cyna-simd-") as directory:
        root = Path(directory).resolve()
        shutil.copy(ROOT / "test/native/debugger" / SOURCE, root / SOURCE)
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
                    replay(Adapter(process), app, SOURCE, [STOP],
                           [("run", "inspect", SOURCE, STOP)], inspect_variables)
                    process.stdin.close()
                    require(process.wait(timeout=5) == 0, "Debug adapter did not exit")
                finally:
                    signal.alarm(0)
                    if process.poll() is None:
                        process.kill()
            print(f"cached={cached}: verified vector lanes and mask bits through DWARF, LLDB and DAP")
        run(compiler, "build", root, "--output", root / "emitted", "--emit-llvm")
        emitted = (root / "emitted.ll").read_text()
        require("flags: DIFlagVector" in emitted and 'name: "mask<16>"' in emitted,
                "Missing SIMD debug type metadata")
        require('name: "resolving"' not in emitted, "Unresolved debug type placeholder")
        print("emitted IR carries vector and mask debug types")


if __name__ == "__main__":
    main()
