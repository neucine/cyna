"""Make a staged macOS toolchain bundle self-contained.

Homebrew bottles ship Mach-O files whose ids and dependencies still point at
the build prefix, either literally (`/opt/homebrew/...`) or through
`@@HOMEBREW_PREFIX@@` placeholders. A published Cyna bundle must instead find
its libraries beside the executable. This module rewrites every non-system
dependency to `@rpath`, copies missing libraries into the bundle, and adds the
loader runpath the tools need.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
from dataclasses import dataclass, field
from pathlib import Path


SYSTEM_PREFIXES = ("/usr/lib/", "/System/", "/Library/")
RPATH_BIN = "@loader_path/../lib"
RPATH_LIB = "@loader_path"


def run(cmd: list[str]) -> None:
    subprocess.run(cmd, check=True, capture_output=True, text=True)


def homebrew_prefix() -> Path:
    override = os.environ.get("HOMEBREW_PREFIX")
    if override:
        return Path(override)
    for candidate in ("/opt/homebrew", "/usr/local"):
        if Path(candidate, "bin", "brew").exists():
            return Path(candidate)
    return Path("/opt/homebrew")


def expand_placeholder(path: str, prefix: Path | None = None) -> Path:
    prefix = prefix or homebrew_prefix()
    expanded = path.replace("@@HOMEBREW_PREFIX@@", str(prefix))
    expanded = expanded.replace("@@HOMEBREW_CELLAR@@", str(prefix / "Cellar"))
    return Path(expanded)


def is_system_dependency(path: str) -> bool:
    return path.startswith(SYSTEM_PREFIXES)


def is_macho(path: Path) -> bool:
    result = subprocess.run(
        ["otool", "-L", str(path)],
        check=False,
        capture_output=True,
        text=True,
    )
    return result.returncode == 0


@dataclass
class MachOInfo:
    path: Path
    dependencies: list[str] = field(default_factory=list)
    identity: str | None = None
    rpaths: list[str] = field(default_factory=list)


def parse_otool_dependencies(output: str) -> list[str]:
    dependencies: list[str] = []
    for line in output.splitlines():
        stripped = line.strip()
        if not stripped or stripped.endswith(":") or " (compatibility version" not in line:
            continue
        dependencies.append(stripped.rsplit(" (compatibility version", 1)[0])
    return dependencies


def parse_otool_identity(output: str) -> str | None:
    lines = [line.strip() for line in output.splitlines() if line.strip()]
    if len(lines) < 2:
        return None
    return lines[1]


def parse_otool_rpaths(output: str) -> list[str]:
    rpaths: list[str] = []
    lines = output.splitlines()
    for index, line in enumerate(lines):
        if "cmd LC_RPATH" not in line:
            continue
        for following in lines[index + 1 : index + 4]:
            match = re.search(r"\bpath (\S+) \(offset", following)
            if match:
                rpaths.append(match.group(1))
                break
    return rpaths


def read_macho(path: Path) -> MachOInfo | None:
    linked = subprocess.run(
        ["otool", "-L", str(path)],
        check=False,
        capture_output=True,
        text=True,
    )
    if linked.returncode != 0:
        return None
    identity = subprocess.run(
        ["otool", "-D", str(path)],
        check=False,
        capture_output=True,
        text=True,
    )
    commands = subprocess.run(
        ["otool", "-l", str(path)],
        check=False,
        capture_output=True,
        text=True,
    )
    return MachOInfo(
        path=path,
        dependencies=parse_otool_dependencies(linked.stdout),
        identity=parse_otool_identity(identity.stdout) if identity.returncode == 0 else None,
        rpaths=parse_otool_rpaths(commands.stdout) if commands.returncode == 0 else [],
    )


def macho_files(stage_root: Path) -> list[Path]:
    files: list[Path] = []
    bin_dir = stage_root / "bin"
    if bin_dir.exists():
        for path in sorted(bin_dir.iterdir()):
            if path.is_file() and not path.is_symlink() and is_macho(path):
                files.append(path)
    lib_dir = stage_root / "lib"
    if lib_dir.exists():
        for path in sorted(lib_dir.glob("*.dylib")):
            if path.is_file() and not path.is_symlink() and is_macho(path):
                files.append(path)
    return files


def ensure_writable(path: Path) -> None:
    path.chmod(path.stat().st_mode | 0o200)


def codesign(path: Path) -> None:
    if shutil.which("codesign") is None:
        return
    run(["codesign", "--force", "--sign", "-", str(path)])


def relocate_darwin_bundle(stage_root: Path, seeds: dict[Path, Path]) -> list[Path]:
    """Rewrite a copied macOS bundle so every dependency is `@rpath`.

    `seeds` maps an original source file to the staged copy that already
    exists in `stage_root`. Dependencies that are not system libraries and are
    not already staged are copied into `lib/` beside the tools.
    """

    if shutil.which("otool") is None or shutil.which("install_name_tool") is None:
        raise SystemExit("macOS relocation requires otool and install_name_tool")

    stage_root = stage_root.resolve()
    lib_dir = stage_root / "lib"
    lib_dir.mkdir(parents=True, exist_ok=True)

    by_source: dict[str, Path] = {}
    source_by_staged: dict[Path, Path] = {}
    by_name: dict[str, Path] = {}
    queue: list[Path] = []
    for source, staged in seeds.items():
        source = source.resolve()
        staged = staged.resolve()
        if not staged.exists():
            raise SystemExit(f"relocation seed does not exist: {staged}")
        by_source[str(source)] = staged
        source_by_staged[staged] = source
        by_name.setdefault(source.name, staged)
        by_name.setdefault(source.resolve().name, staged)
        by_name.setdefault(staged.name, staged)
        queue.append(staged)

    processed: set[Path] = set()
    copied: list[Path] = []
    while queue:
        path = queue.pop()
        if path in processed:
            continue
        processed.add(path)
        info = read_macho(path)
        if info is None:
            continue

        ensure_writable(path)
        changes: list[list[str]] = []
        is_library = path.parent == lib_dir

        if is_library and info.identity is not None:
            wanted = f"@rpath/{path.name}"
            if info.identity != wanted:
                changes.append(["-id", wanted])

        for dependency in info.dependencies:
            if is_system_dependency(dependency):
                continue
            if dependency.startswith(("@executable_path/", "@loader_path/")):
                continue
            if dependency.startswith("@rpath/"):
                name = dependency[len("@rpath/") :]
                staged = by_name.get(name)
                if staged is None and (lib_dir / name).exists():
                    staged = lib_dir / name
                if staged is None and path in source_by_staged:
                    origin = source_by_staged[path]
                    for directory in (origin.parent, origin.parent.parent / "lib"):
                        candidate = directory / name
                        if candidate.is_file():
                            staged = lib_dir / name
                            if not staged.exists():
                                shutil.copy2(candidate, staged)
                                ensure_writable(staged)
                                copied.append(staged)
                                queue.append(staged)
                            by_source[str(candidate.resolve())] = staged
                            source_by_staged[staged] = candidate
                            by_name.setdefault(name, staged)
                            break
                if staged is None:
                    raise SystemExit(f"{path} needs unresolvable dependency {dependency}")
                wanted = f"@rpath/{staged.name}"
                if dependency != wanted:
                    changes.append(["-change", dependency, wanted])
                continue

            source = expand_placeholder(dependency)
            if not source.is_file():
                raise SystemExit(f"{path} depends on missing library {dependency}")
            key = str(source.resolve())
            staged = by_source.get(key)
            if staged is None:
                staged = lib_dir / source.name
                if not staged.exists():
                    shutil.copy2(source, staged)
                    ensure_writable(staged)
                    copied.append(staged)
                    queue.append(staged)
                by_source[key] = staged
                source_by_staged[staged] = source
                by_name.setdefault(source.name, staged)
                by_name.setdefault(source.resolve().name, staged)
            changes.append(["-change", dependency, f"@rpath/{staged.name}"])

        wanted_rpath = RPATH_LIB if is_library else RPATH_BIN
        if wanted_rpath not in info.rpaths:
            changes.append(["-add_rpath", wanted_rpath])

        if not changes:
            continue
        command = ["install_name_tool"]
        for change in changes:
            command.extend(change)
        command.append(str(path))
        try:
            run(command)
        except subprocess.CalledProcessError as error:
            raise SystemExit(
                f"failed to relocate {path}: {error.stderr or error.stdout}".strip()
            ) from error
        codesign(path)

    return copied


def verify_darwin_bundle(stage_root: Path) -> None:
    """Fail if a staged tool still points outside the bundle."""

    stage_root = stage_root.resolve()
    lib_dir = stage_root / "lib"
    problems: list[str] = []
    for path in macho_files(stage_root):
        info = read_macho(path)
        if info is None:
            continue
        if path.parent == lib_dir and info.identity is not None:
            if not info.identity.startswith("@rpath/"):
                problems.append(f"{path}: id is {info.identity}")
        for dependency in info.dependencies:
            if is_system_dependency(dependency):
                continue
            if dependency.startswith(("@loader_path/", "@executable_path/")):
                continue
            if not dependency.startswith("@rpath/"):
                problems.append(f"{path}: dependency is {dependency}")
                continue
            name = dependency[len("@rpath/") :]
            if not (lib_dir / name).is_file():
                problems.append(f"{path}: missing bundled library {name}")
    if problems:
        raise SystemExit("bundle is not relocatable:\n" + "\n".join(problems))

    clang = stage_root / "bin" / "clang"
    if clang.is_file():
        run([str(clang), "--version"])
