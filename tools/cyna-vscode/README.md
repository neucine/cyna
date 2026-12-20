# Cyna VS Code Extension

VS Code language support for Cyna.

## Features

- `.cy` file association
- TextMate syntax highlighting for current Cyna syntax
- Distinct highlighting for `///` declaration docs and `//!` module docs
- Compiler-backed diagnostics on open and save
- Go-to definition for compiler-resolved symbols across loaded modules
- Go-to type definition for inferred and imported values
- Hover for same-file declarations, declaration docs through the language server, simple inferred local types, imported module namespaces, and selected imported public declarations
- Semantic completion from the language server for visible locals and parameters, current-module declarations, imported module namespaces, selected imported declarations, struct fields and methods, enum cases, and core language keywords
- Completion after `.` for module members, struct fields, methods, enum cases, and protocol members
- Document formatting through the Cyna formatter
- Signature help with parameter names, types, return types, and active argument tracking
- Inferred local type hints
- AST-based folding ranges for multi-line blocks
- Expand and shrink selection ranges for tokens, calls, blocks, and lines
- Clickable links for import paths
- Document highlights from compiler symbol references
- Find references across loaded modules
- Rename from verified compiler symbol identity, including cross-module edits
- Go to implementation for protocol methods and protocol types
- Call hierarchy for incoming and outgoing function and method calls
- Document symbols for the outline view
- Workspace symbol search across `.cy` files, including declarations and members
- Semantic highlighting for declarations, references, members, parameters, keywords, strings, and numbers
- Quick fixes for compiler diagnostics with machine applicable edits
- Line comments with `//`
- Bracket and quote auto-closing
- Basic folding markers with `// region` and `// endregion`

Diagnostics shell out to the Cyna compiler. By default the extension runs:

```sh
cyna check <file>
```

You can override this with `cyna.compiler.command` and
`cyna.compiler.args`. Use `${file}` inside args for the current document path.
If your command depends on a specific repo root, set `cyna.compiler.cwd` too.

For example, to use the local repo build in a workspace, configure:

```json
{
  "cyna.compiler.command": "zig",
  "cyna.compiler.args": ["build", "run", "--", "check", "${file}"],
  "cyna.compiler.cwd": "${workspaceFolder}"
}
```

`cyna.compiler.cwd` supports absolute paths, workspace-relative paths,
`${workspaceFolder}`, `${file}`, and `${fileDirname}`.

Set `cyna.diagnostics.enabled` to `false` to hide compiler diagnostics without
disabling language features. Set `cyna.lsp.enabled` to `false` to stop the
language server itself.

The current navigation is intentionally lightweight. Cross-file support follows
the current import model:

- `import std;` contributes the module namespace binding `std`
- `import foo.bar;` contributes the module namespace binding `bar`
- `import foo.bar as baz;` contributes the namespace binding `baz`
- `import { name } from foo.bar;` contributes the selected exported declaration
- `import { name as local } from foo.bar;` contributes the selected declaration under `local`

Source files do not declare `module ...;`; the normalized file path is the
module path. Redundant self-aliases such as `import foo.bar as bar;` are meant
to be rejected by the compiler.

Non-builtin imports are resolved from the package root used by the current
workspace, typically `src/` for a package directory.

Completion uses the language server first and falls back to the extension's
local symbol index if the server cannot answer. The fallback still covers only
same-file symbols.

Formatting, folding, selection ranges, import links, signature help, inlay
hints, references, rename, and implementation navigation use the language
server. The extension still keeps a same-file index as a fallback when the
language server cannot answer.

Signature help shows declaration comments. Quick fixes can import public
declarations from other source files in the same package, add a missing
protocol method stub, or add a reported missing enum or union switch arm.
Auto-import reads saved source files; save a new declaration before expecting
it in suggestions. Each switch fix adds one reported arm, so repeat it if
the switch is missing more than one case.

## Debug a Cyna project

On an Apple silicon Mac, open the folder containing `cyna.toml`. Use a
native debug build, a Cyna compiler that writes a `.dSYM`, and Apple
command line tools with `lldb-dap`. Check the adapter with
`xcrun -f lldb-dap`. Save your changes and set a breakpoint on an
executable line in a `.cy` file. Press **F5** and select **Cyna (LLDB)**.

Each launch builds `build/<folder-name>-debug` and checks its debug
symbols and the compiler-owned `*.cyna-debug.json` manifest. Before launch,
the extension verifies the selected compiler, recorded source, configuration
and native inputs, executable bytes, and dSYM hashes and UUIDs. It stops with
a rebuild message if any of them changed. The compiler uses its build cache
when possible. Check **Output** → **Cyna Debug** for progress. Stop the
session and press **F5** again after editing. The running process still uses
the original sources.

If you move a built project, keep the executable, `.dSYM` and manifest
together. The extension resolves the recorded relative paths from the new
location and passes the old-to-new root mapping to `lldb-dap`. If the current
sources live somewhere else, set `sourceRoot` in the launch or attach entry.

To attach to a running program, use an `attach` entry with its `pid` and
optional `program` (default `build/<folder-name>-debug`):

```json
{
  "name": "Attach to Cyna process",
  "type": "cyna",
  "request": "attach",
  "pid": 12345
}
```

Before attaching, the extension checks that the loaded executable matches the
manifest. A different executable stops the attach. If the loaded image cannot
be read, or no manifest describes the build, the session still starts but is
labeled `(unverified)` with a warning.

Release builds omit debug symbols by default. To debug optimized code, set
`[build] debug_info = true` with `opt = "release"` in `cyna.toml`. Optimized
values may be reconstructed from registers or omitted when the optimizer
removes them; use debug mode for complete ownership and lifetime inspection.

To supply arguments, add a launch configuration in `.vscode/launch.json`.
For a VM project running a class file, use an entry like this one.

```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Run HelloWorld",
      "type": "cyna",
      "request": "launch",
      "args": ["examples/classes/HelloWorld.class"]
    }
  ]
}
```

Set `compiler` in the launch entry to choose a specific executable.
Otherwise the extension uses `cyna.compiler.command`, a workspace
`zig-out/bin/cyna` if present, or `cyna` from the editor's PATH.
The program runs from the project folder.

Use **F10** to step over, **F11** to enter a call, and **Shift+F11**
to return. Argument evaluation can enter runtime helpers first.
Select a frame in **Call Stack** to inspect its scalar parameters and
locals in **Variables**. Add a name to **Watch** to follow its value.
LLDB uses its own expression syntax. Composite and owned values may be absent.

## Local Development

1. Open this folder in VS Code:

   ```sh
   code tools/cyna-vscode
   ```

2. Press `F5` to launch an Extension Development Host.
3. Open `samples/sample.cy` in the Extension Development Host.

## Packaging

Install `vsce` if needed:

```sh
npm install -g @vscode/vsce
```

Package the extension:

```sh
cd tools/cyna-vscode
vsce package
```

The repository keeps the packaged `cyna-<version>.vsix` beside the extension.
`scripts/check_release_integrations.py` checks that its archive matches the
source files. Repackage and include the updated archive after changing any
extension file. For the current 0.0.21 release that archive is
`cyna-0.0.21.vsix`.
