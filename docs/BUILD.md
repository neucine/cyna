# Build Cyna projects

This guide covers project setup, commands, manifest settings, and build
outputs. See [Toolchain](TOOLCHAIN.md) for installation and
[the language spec](SPEC.md) for source syntax.

## Start a project

Create `cyna.toml` in the project directory.

```toml
name = "hello"
version = "0.1.0"
src = "src"
type = "exe"
entry = "src/main.cy"
```

Create `src/main.cy`.

```cyna
fn main(): i32 {
    println("Hello, Cyna!");
    return 0;
}
```

Run these commands from the project directory.

```sh
cyna check .
cyna run .
cyna build .
```

The build writes `build/hello`. A standalone source file can also be built
without a manifest. For example, `cyna build hello.cy` writes
`hello.native` beside the source file.

## Commands

| Command | Use it to |
| --- | --- |
| `cyna check .` | Check source and report diagnostics without generating an executable. |
| `cyna build .` | Build the selected target or produce the requested output files. |
| `cyna run .` | Build and run a native executable. |
| `cyna test .` | Discover and run `*.test.cy` files on the native host. |
| `cyna clean .` | Remove the project's `build/` and `.cyna-cache/` directories. |
| `cyna install .` | Prepare the distribution and install or verify project dependencies. |
| `cyna package` | Build, pack, or publish package artifacts. |
| `cyna fmt` | Format Cyna source files. |
| `cyna doc` | Generate Markdown API documentation. |
| `cyna lsp` | Start the language server for an editor. |
| `cyna version` | Print the compiler version. |

## Manifest settings

Paths in a project manifest are relative to the package directory unless they
are absolute. The `src` field selects the source directory. The `entry`
field names the entry file relative to the package directory. An executable
commonly uses `src/main.cy`, and a library commonly uses `src/lib.cy`.

| Setting | Purpose |
| --- | --- |
| `name`, `version` | Package name and version. |
| `src`, `entry` | Source directory and entry file. |
| `type` | Output kind: `exe`, `staticlib`, or `sharedlib`. |
| `[build].target` | `native` or a supported target triple. See [Toolchain](TOOLCHAIN.md). |
| `[build].cpu`, `features` | CPU selection and code-generation features such as `["+avx2"]`. |
| `[build].opt` | `debug`, `release` (optimization level 2), or `release-fast` (level 3). |
| `[build].debug_info` | Include source and variable debug information in optimized builds. |
| `[build].cross_module` | Cross-module optimization mode. |
| `[build].vectorize` | Enable vectorization hints for eligible loops. |
| `[build].emit` | Select output files by name, such as `emit = ["ll", "c-header"]`. |
| `[build].leak_check` | Add the runtime leak-check hook to an executable. |
| `[test].dir` | Directory to search for test files. |
| `[link].libs`, `search_paths` | Native libraries and library search paths. |
| `[link].script`, `entry_symbol` | Linker script and entry symbol for an executable. |
| `[c]`, `[asm]` | Companion sources, include paths, and compiler flags. |

For example, set the optimization mode for a native release executable.

```toml
[build]
target = "native"
opt = "release"
```

The default cross-module mode is `auto`. Use `off` to keep modules separate,
or `single` to request one LLVM module for an executable. For hosted macOS
executables, `lto` enables link-time optimization with a matching
`libLTO.dylib`. Use `--cross-module <mode>` for a single
build. `--vectorize` enables vectorization hints for a single build.
`--debug-info` enables debug information for a single build.

Release modes omit debug information by default. To keep debugging symbols
while optimizing code, enable `debug_info = true` in `[build]` or pass
`--debug-info` to `cyna build`.

```toml
[build]
opt = "release"
debug_info = true
```

The optimizer may keep a value in a register instead of its original stack
slot, combine several assignments, or remove a value entirely. LLDB and lldb-dap
then show the value reconstructed from the optimized program when it is known,
or report it as unavailable when it is not. A moved or dropped binding is not
read from old storage.

For hosted allocation diagnostics, build with `leak_check = true` and
set `CYNA_LEAK_DIAGNOSTICS=1` when running the executable. The shutdown check
reports tracked allocations that were still live and aborts if any remain.

## Dependencies

The distribution supplies `std`. Import it directly from source.

Declare other dependencies in `[dependencies]`. For example:

```toml
[dependencies]
util = { path = "../util" }
```

Run `cyna install .` to install or verify the manifest dependencies and update
the lockfile. A versioned dependency can use `{ version = "0.2.0" }` to select
a package from the configured artifact source or the local package store.

If the dependency declares an entry module, `import util;` binds that module.
A qualified import such as `import util.format;` selects a specific module.

When an imported package declares C sources, the build compiles them with that
package's include paths and flags. Keep packaged C sources and headers under
the package's source directory so installation includes them.

## Build outputs

With the default settings, `cyna build .` links the artifact selected by
`type`. For a project named `hello`, the default executable path is
`build/hello`, a static library is `build/libhello.a`, and a shared library
uses the platform's shared-library suffix.

On macOS, a native debug build, or an optimized build with `debug_info`
enabled, uses `dsymutil` from the Xcode command line tools to write
`build/hello.dSYM` beside `build/hello`. Keep them together when moving the
executable. To try source stepping on Apple silicon,
run `cyna build .` and then `lldb build/hello` from the project directory.
Replace `hello` with your project name and line 4 with a line that calls
another Cyna function. At the LLDB prompt, run these commands in order.

```text
breakpoint set --file main.cy --line 4
run
step
bt
finish
next
continue
```

`step` enters the function and `bt` shows its caller. `finish` can stop
back on the call line before `next` advances. You may see a return or
error propagation line twice as the function exits. Rebuild after editing
the source.

Debug builds also write `build/hello.cyna-debug.json` beside the executable.
The manifest format is tied to the compiler, so rebuild after upgrading. It
records the compiler and toolchain identity, build settings, source and
configuration inputs, C and assembly header dependencies, their hashes and
project-relative paths, and a path-remap entry. The executable and
debug-symbol hashes and UUIDs are recorded too. The
compiler publishes this manifest after the artifacts and checks that its
inputs did not change during the build. Editors use it to reject stale
sources or mismatched symbols before starting a debug session. Keep the
manifest with the executable and `.dSYM`; if you move the whole project
together, the relative paths still verify and the editor maps the old root to
the new one. To point a relocated build at different current sources, set
`sourceRoot` in the launch or attach configuration. Lean release builds do
not write it.

At a breakpoint, run `frame variable` to list parameters and locals in
the selected frame. Use `frame variable total` or `expression -- total`
to read a variable named `total`. Stop on the statement after an assignment
to see its new value. Inside a switch arm, LLDB can list both a payload
and an outer local with the same name. The expression selects the inner one.

Native debug builds expose stack-backed booleans, standard 8-, 16-, 32-
and 64-bit integers, and floating-point values. LLDB may display `int`
for `i32` and an LLDB vector type for Cyna vectors. Vector values show their
lanes; masks show packed `lane0`, `lane1`, and later bits as booleans. It uses
its own expression syntax. Result values show their state and payload; the
trailing failure-trace handle stays hidden. Owned containers, borrowed
projections and results use the runtime handles and fields actually stored by
the lowered program. Optimized builds may reconstruct only part of a value or
omit it when the optimizer removes the value; use a debug build for complete
ownership and lifetime inspection.

Use `--output <path>` to set the linked artifact's path and the path prefix
for requested extra files. For example, this command writes `build/hello.ll`.

```sh
cyna build . --emit-ll --output build/hello
```

Text-only flags write the requested files and skip linking. Run the build
without those flags when you also need the default executable.
`--emit-obj` writes an object file and skips linking unless a linked output
such as `--emit-elf` is also requested.

| Flag | File and purpose |
| --- | --- |
| `--emit-tok` | `.tok`, token listing. |
| `--emit-ast` | `.ast`, versioned declaration summary. |
| `--emit-sir`, `--emit-lir` | `.sir`, `.lir`, compiler intermediate representations. |
| `--emit-facts` | `.facts`, compiler analysis facts. |
| `--emit-ll` or `--emit-llvm` | `.ll`, LLVM IR. |
| `--emit-c-header` | `.h`, declarations for exported C ABI functions. |
| `--emit-asm-include` | `.asm.inc`, definitions for `export asm const`. |
| `--emit-obj` | `.o`, native object file. |
| `--emit-elf`, `--emit-bin`, `--emit-hex` | `.elf`, `.bin`, `.hex`, linked images. |

Freestanding binary and hex outputs require a linker script and an entry
symbol in `[link]`. Use `cyna build` to produce artifacts for other targets
and run them in the target environment. `cyna run` and `cyna test` execute
on the native host.

`--verbose` shows build progress, `--timings` reports timings, and
`--jobs <count>` limits build worker parallelism. Build caches live under the
project's `.cyna-cache/`. Run `cyna clean .` to rebuild without those caches.

## Header emission

Use `export c` declarations and C-layout types at the public boundary. See
the [C interop rules](SPEC.md#23-c-interop) for valid signatures.

From a checkout of the Cyna repository, generate and check the example header.

```sh
cyna build examples/c_header_consumer/api.cy --emit-c-header --output build/c_header_consumer
cc -std=c11 -c examples/c_header_consumer/consumer.c -I build -o build/c_header_consumer_consumer.o
```

## Source formatting

```sh
cyna fmt
cyna fmt src/main.cy --check
```

With no path, formatting walks the current directory. You can pass files or
directories. Directory walks skip hidden entries, symlinks, and the
`build`, `zig-out`, `dist`, and `node_modules` directories.

The formatter preserves comments and literal contents. It can omit a redundant
constructor type in a typed binding and simplify certain casts and slice calls
when it can verify the rewrite. Use `--check` to report changes without
writing. It exits with status 1 when a file needs changes or an input fails.

In the Cyna repository, `./scripts/format.sh --check` checks the maintained
source directories. Set `CYNA_BIN` to select the compiler used by that script.

## API documentation

```sh
cyna doc src/main.cy
cyna doc . --output api.md
cyna doc . --output api.md --check
```

Pass a source file to document one module or a package directory to document
its declared modules. Output is Markdown. Use `--include-private` to include
private declarations and `--title <text>` to set the title. Use `--check`
with `--output` to verify an existing generated file.
