"""Replay source steps through Apple LLDB and lldb-dap on macOS arm64."""

import argparse
import json
import re
import shutil
import signal
import subprocess
import tempfile
from pathlib import Path

from check_debugger_baseline import ROOT, require, run


CALL = [
    ("run", "main", "main.cy", 4),
    ("step", "answer", "helper.cy", 2),
    ("finish", "main", "main.cy", 4),
    ("next", "main", "main.cy", 5),
]


def flow_steps():
    for fail in (False, True):
        yield ("continue" if fail else "run", "work", "flow.cy", 16)
        for line in (17, 18, 17, 18, 17, 20, 21, 22, 21, 22, 21, 24):
            yield ("next", "work", "flow.cy", line)
        yield ("step", "check", "flow.cy", 8)
        yield ("next", "check", "flow.cy", 9 if fail else 11)
        yield ("finish", "work", "flow.cy", 24)
        if not fail:
            yield ("next", "work", "flow.cy", 25)
        yield ("next", "work", "flow.cy", 15)
        yield ("next", "cleanup", "flow.cy", 4)
        yield ("next", "work", "flow.cy", 15)
        for line in ([24, 24] if fail else [27, 27]):
            yield ("next", "work", "flow.cy", line)
        yield ("next", "main", "flow.cy", 35 if fail else 34)
        yield ("next", "main", "flow.cy", 36 if fail else 35)


def check_frame(actual, expected, allow_optimized=False):
    name, path, line = actual
    function, source, number = expected
    if allow_optimized:
        name = name.removesuffix(" [opt]")
    require((name == function or name.endswith("_" + function))
            and (path, int(line)) == (source, number), f"{actual} != {expected}")


def batch(app, source, breaks, steps):
    commands = [f"breakpoint set -f {source} -l {line}" for line in breaks]
    for command, function, _, _ in steps:
        commands.append(command)
        if function == "answer":
            commands.append("bt")
    commands.append("continue")
    log = run("lldb", "--no-lldbinit", "--batch",
              *(arg for command in commands for arg in ("-o", command)), app)
    frames = re.findall(r"^ +frame #0: .*?`([^\s(]+)(?:\(.*\))? at (\S+\.cy):(\d+)", log, re.M)
    require(len(frames) == len(steps) == len(re.findall(r"^Process \d+ stopped", log, re.M))
            and "exited with status = 42" in log, log)
    for frame, step in zip(frames, steps):
        check_frame(frame, step[1:])
    if source == "main.cy":
        require(re.search(r"frame #1: .*`main at main.cy:4:", log), log)


class Adapter:
    def __init__(self, process):
        self.process = process
        self.sequence = 0
        self.pending = []

    def send(self, command, **arguments):
        self.sequence += 1
        self.write(dict(seq=self.sequence, type="request", command=command, arguments=arguments))
        return self.sequence

    def write(self, message):
        data = json.dumps(message).encode()
        self.process.stdin.write(f"Content-Length: {len(data)}\r\n\r\n".encode() + data)
        self.process.stdin.flush()

    def wait(self, key):
        signal.alarm(15)
        while True:
            for index, message in enumerate(self.pending):
                if message.get("event", message.get("request_seq", message.get("id"))) == key:
                    signal.alarm(0)
                    self.pending.pop(index)
                    return message.get("body", message.get("result", {}))
            stream = self.process.stdout
            header = stream.readline()
            require(header.startswith(b"Content-Length:") and stream.readline() == b"\r\n",
                    f"Bad adapter header waiting for {key}: {header!r}")
            message = json.loads(stream.read(int(header.split()[1])))
            require(message.get("success", True) and "error" not in message, message)
            self.pending.append(message)


def replay(client, app, source, breaks, steps, inspect=None, allow_optimized=False):
    client.wait(client.send("initialize", adapterID="lldb", pathFormat="path",
                            linesStartAt1=True, columnsStartAt1=True))
    launch = client.send("launch", program=str(app), cwd=str(app.parent))
    client.wait("initialized")
    result = client.wait(client.send("setBreakpoints", source={"path": str(app.parent / source)},
                                     breakpoints=[{"line": line} for line in breaks]))
    require([point["line"] for point in result["breakpoints"] if point["verified"]] == breaks, result)
    client.wait(client.send("configurationDone"))
    client.wait(launch)
    actions = {"finish": "stepOut", "step": "stepIn", "next": "next", "continue": "continue"}
    for command, function, filename, line in steps:
        if command != "run":
            client.wait(client.send(actions[command], threadId=thread))
        stop = client.wait("stopped")
        reason = "breakpoint" if command in ("run", "continue") or function == "cleanup" else "step"
        require(stop["reason"] == reason, stop)
        thread = stop["threadId"]
        frames = client.wait(client.send("stackTrace", threadId=thread))["stackFrames"]
        expected = [(function, filename, line)]
        if function == "answer":
            expected.append(("main", "main.cy", 4))
        for index, (name, file, number) in enumerate(expected):
            frame = frames[index]
            check_frame((frame["name"], frame["source"]["path"], frame["line"]),
                        (name, str(app.parent / file), number), allow_optimized)
        if inspect:
            inspect(client, frames, line)
    client.wait(client.send("continue", threadId=thread))
    exit_event = client.wait("exited")
    require(exit_event["exitCode"] == 42, exit_event)
    client.wait("terminated")
    client.wait(client.send("disconnect"))


def timeout(signum, frame):
    raise TimeoutError("No matching protocol reply within 15 seconds")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    compiler = parser.parse_args().compiler.resolve()
    adapter = run("xcrun", "-f", "lldb-dap").strip()
    signal.signal(signal.SIGALRM, timeout)
    for source, breaks, steps in [("main.cy", [4], CALL), ("flow.cy", [16, 4], list(flow_steps()))]:
        with tempfile.TemporaryDirectory(prefix="cyna-step-") as directory:
            root = Path(directory).resolve()
            for fixture in (ROOT / "test/native/debugger").glob("*.cy"):
                shutil.copy(fixture, root)
            app = root / "app"
            for cached in (False, True):
                if cached:
                    app.unlink()
                    shutil.rmtree(root / "app.dSYM")
                log = run(compiler, "build", root / source, "--output", app, "--verbose")
                require(("reusing cached native build" in log) == cached, log)
                require((root / "app.dSYM/Contents/Resources/DWARF/app").is_file(), log)
                batch(app, source, breaks, steps)
                with subprocess.Popen([adapter], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as process:
                    try:
                        replay(Adapter(process), app, source, breaks, steps)
                        process.stdin.close()
                        process.wait(timeout=5)
                    finally:
                        signal.alarm(0)
                        if process.poll() is None:
                            process.kill()
                print(f"{source} cached={cached}: {len(steps)} matching LLDB and DAP stops")


if __name__ == "__main__":
    main()
