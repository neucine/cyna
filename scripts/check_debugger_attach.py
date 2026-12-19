"""Check relocated source maps and process attach on Apple silicon."""

import argparse
import json
import shutil
import signal
import subprocess
import tempfile
import time
from pathlib import Path

from check_debugger_baseline import ROOT, require, run
from check_debugger_stepping import Adapter, timeout


SPIN_LINE = 6
MAIN_LINE = 13


def check_frames(frames, source):
    print([(frame.get("name"), frame.get("source", {}).get("path"), frame.get("line"))
           for frame in frames[:2]])
    require(len(frames) >= 2, frames)
    require((frames[0].get("name") == "spin" or frames[0].get("name", "").endswith("_spin"))
            and Path(frames[0]["source"]["path"]) == source
            and frames[0]["line"] == SPIN_LINE, frames[0])
    require(frames[1].get("name") == "main"
            and Path(frames[1]["source"]["path"]) == source
            and frames[1]["line"] == MAIN_LINE, frames[1])


def launch_check(adapter, program, source, source_map):
    process = subprocess.Popen([adapter], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    try:
        client = Adapter(process)
        client.wait(client.send("initialize", adapterID="lldb", pathFormat="path",
                                linesStartAt1=True, columnsStartAt1=True))
        launch = client.send("launch", program=str(program), cwd=str(program.parent),
                             sourceMap=source_map)
        client.wait("initialized")
        result = client.wait(client.send("setBreakpoints", source={"path": str(source)},
                                         breakpoints=[{"line": SPIN_LINE}]))
        require(any(point.get("verified") for point in result["breakpoints"]), result)
        client.wait(client.send("configurationDone"))
        client.wait(launch)
        stop = client.wait("stopped")
        require(stop.get("reason") == "breakpoint", stop)
        frames = client.wait(client.send("stackTrace", threadId=stop["threadId"]))["stackFrames"]
        check_frames(frames, source)
        client.wait(client.send("disconnect", terminateDebuggee=True))
    finally:
        if process.poll() is None:
            process.kill()


def attach_check(adapter, program, source, source_map):
    child = subprocess.Popen([str(program)])
    process = None
    try:
        time.sleep(0.3)
        process = subprocess.Popen([adapter], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        client = Adapter(process)
        client.wait(client.send("initialize", adapterID="lldb", pathFormat="path",
                                linesStartAt1=True, columnsStartAt1=True))
        attach = client.send("attach", program=str(program), pid=child.pid,
                             cwd=str(program.parent), sourceMap=source_map)
        client.wait("initialized")
        result = client.wait(client.send("setBreakpoints", source={"path": str(source)},
                                         breakpoints=[{"line": SPIN_LINE}]))
        require(any(point.get("verified") for point in result["breakpoints"]), result)
        client.wait(client.send("configurationDone"))
        client.wait(attach)
        stop = client.wait("stopped")
        require(stop.get("reason") == "breakpoint", stop)
        frames = client.wait(client.send("stackTrace", threadId=stop["threadId"]))["stackFrames"]
        check_frames(frames, source)
        client.wait(client.send("disconnect", terminateDebuggee=True))
    finally:
        if process is not None and process.poll() is None:
            process.kill()
        if child.poll() is None:
            child.kill()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    compiler = parser.parse_args().compiler.resolve()
    adapter = run("xcrun", "-f", "lldb-dap").strip()
    signal.signal(signal.SIGALRM, timeout)
    with tempfile.TemporaryDirectory(prefix="cyna-debug-attach-") as directory:
        base = Path(directory).resolve()
        old_root = base / "project"
        old_root.mkdir()
        shutil.copy(ROOT / "test/native/debugger/attach.cy", old_root / "attach.cy")
        program = old_root / "app"
        log = run(compiler, "build", old_root / "attach.cy", "--output", program, "--verbose")
        require("wrote debug manifest" in log, log)
        manifest = json.loads(Path(f"{program}.cyna-debug.json").read_text())
        require(manifest["paths"]["root"] == str(old_root), manifest["paths"])
        require(manifest["paths"]["executable"] == "app", manifest["paths"])
        require(any(item.get("relative") == "attach.cy" for item in manifest["inputs"]),
                manifest["inputs"])

        new_root = base / "relocated"
        old_root.rename(new_root)
        moved_program = new_root / "app"
        source = new_root / "attach.cy"
        source_map = [[str(old_root), str(new_root)]]
        launch_check(adapter, moved_program, source, source_map)
        print("relocated launch restored breakpoints and source frames")
        attach_check(adapter, moved_program, source, source_map)
        print("attach identified the loaded executable and mapped relocated frames")


if __name__ == "__main__":
    main()
