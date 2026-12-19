"""Check native Cyna symbol generation and cache restoration on Apple silicon."""

import argparse
import platform
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def run(*args, expected=0):
    result = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=120)
    if result.returncode != expected:
        raise SystemExit(f"{args} exited {result.returncode}\n{result.stdout}")
    return result.stdout


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def check_symbols(executable, companion, line=2):
    run(executable, expected=42)
    identities = run("dwarfdump", "--uuid", executable, companion)
    print(identities)
    uuids = re.findall(r"UUID: ([0-9A-Fa-f-]+)", identities)
    require(len(uuids) == 2 and uuids[0] == uuids[1], "Missing or mismatched debug UUID")
    table = run("dwarfdump", "--debug-line", companion)
    for filename, number in (("main.cy", 4), ("helper.cy", line)):
        units = table.split("debug_line[")
        require(any(f'"{filename}"' in unit and re.search(rf"^0x[0-9a-fA-F]+\s+{number}\s+", unit, re.M)
                    for unit in units), f"Missing {filename}:{number} in dSYM")
    lookup = run("lldb", "--no-lldbinit", "--batch",
                 "-o", "breakpoint set -f main.cy -l 4",
                 "-o", f"breakpoint set -f helper.cy -l {line}",
                 "-o", "run", "-o", "continue", "-o", "bt", "-o", "continue", executable)
    print(lookup)
    require(re.search(r"Breakpoint 1:.*main\.cy:4\b", lookup), "Caller breakpoint moved")
    require(re.search(rf"Breakpoint 2:.*helper\.cy:{line}\b", lookup), "Helper breakpoint moved")
    require("stop reason = breakpoint 1." in lookup and "stop reason = breakpoint 2." in lookup,
            "Expected both breakpoints to fire")
    trace = lookup.split("(lldb) bt")[-1]
    require(re.search(rf"frame #0:.*answer.*helper\.cy:{line}\b", trace) and
            re.search(r"frame #1:.*main.*main\.cy:4\b", trace), "Incorrect source backtrace")
    require("exited with status = 42" in trace, "Unexpected process exit")
    return uuids[0]


def inspect(compiler, directory):
    for source in (ROOT / "test/native/debugger").glob("*.cy"):
        shutil.copy(source, directory)
    build = (compiler, "build", directory / "main.cy", "--output")
    executable = directory / "app"
    print(run(compiler, "version").strip())
    log = run(*build, executable, "--verbose")
    require("invalid debug info" not in log and "ignoring invalid" not in log, log)
    print(log)
    require("module-1.o" in log, "Expected a partitioned native link")
    companion = directory / "app.dSYM"
    original = check_symbols(executable, companion)
    executable.unlink()
    shutil.rmtree(companion)
    cached = run(*build, executable, "--verbose")
    require("reusing cached native build" in cached, cached)
    require(check_symbols(executable, companion) == original, "Cache changed the executable")
    (companion / "Contents/Resources/DWARF/app").write_bytes(b"damaged")
    run(*build, executable)
    require(check_symbols(executable, companion) == original, "Damaged symbols survived restore")
    shutil.rmtree(directory / ".cyna-cache/builds")
    relink = run(*build, executable, "--verbose")
    require("0 compiled" in relink and "dsymutil" in relink, relink)
    check_symbols(executable, companion)

    run(*build, directory / "combined", "--emit-lir", "--emit-llvm", "--emit-facts")
    facts = (directory / "combined.facts").read_text()
    require(re.search(r"fn .*_answer:.*single_call_site=yes alwaysinline=no", facts),
            "Debug facts must keep the helper frame")
    lowered = (directory / "combined.lir").read_text()
    for operation, location in (("return", "helper.cy:2:5"), ("call", "main.cy:4:11"),
                                ("return", "main.cy:5:5")):
        require(any(operation in line and line.endswith(location) for line in lowered.splitlines()),
                f"Missing {operation} at {location}")
    run(*build, directory / "combined", "--emit-obj")
    ir = (directory / "combined.ll").read_text()
    require("isOptimized: false" in ir, "Debug compile unit marked optimized")
    definitions = re.findall(r"^define .*", ir, re.MULTILINE)
    print("\n".join(definitions))
    for artifact in (directory / "combined.o", executable):
        symbols = run("nm", artifact)
        print(artifact, re.findall(r"^.* T _(?:main|cyna_fn_\w+_answer)$", symbols, re.MULTILINE))
        require(" T _main" in symbols and "_answer" in symbols, "Missing fixture symbols")
        lines = run("dwarfdump", "--debug-line", artifact)
        print(artifact, re.findall(r'name: ".*\.cy"', lines))
        if artifact != executable:
            require("helper.cy" in lines, "Imported helper lacks object line information")

    require(any("_answer(" in line and "!dbg" in line for line in definitions),
            "Missing helper metadata")
    require(not any("_answer(" in line and "alwaysinline" in line for line in definitions),
            "Debug helper was forced inline")
    require(any("@main(" in line and "!dbg" in line for line in definitions),
            "Missing caller metadata")
    helper = directory / "helper.cy"
    helper.write_text("\n" + helper.read_text())
    run(*build, executable)
    check_symbols(executable, companion, line=3)
    blocked = directory / "blocked.dSYM"
    blocked.write_text("preserve")
    failure = run(*build, directory / "blocked", expected=1)
    require("could not generate debug symbols" in failure and blocked.read_text() == "preserve",
            failure)
    (directory / "cyna.toml").write_text('entry = "main.cy"\n[build]\nopt = "release"\n')
    run(compiler, "build", directory, "--output", directory / "release")
    require(not (directory / "release.dSYM").exists(), "Unexpected release companion")
    run(compiler, "build", directory, "--output", directory / "release", "--emit-llvm", "--emit-facts")
    require("isOptimized: true" in (directory / "release.ll").read_text(),
            "Release compile unit missing optimization flag")
    require(re.search(r"fn .*_answer:.*single_call_site=yes alwaysinline=yes",
                      (directory / "release.facts").read_text()), "Release lost helper inlining")
    print("Verified fresh, restored and relinked debug symbols")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=ROOT / "zig-out/bin/cyna")
    args = parser.parse_args()
    if platform.system() != "Darwin" or platform.machine() != "arm64":
        print("SKIP requires macOS arm64")
        return
    for tool in ("nm", "dwarfdump", "dsymutil", "lldb"):
        if not shutil.which(tool):
            print(f"SKIP missing {tool}")
            return
    with tempfile.TemporaryDirectory(prefix="cyna-debug-") as directory:
        inspect(args.compiler.resolve(), Path(directory))


if __name__ == "__main__":
    main()
