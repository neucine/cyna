# Standard library and runtime API

This reference covers the APIs you can call from ordinary Cyna code: language
builtins, prelude types, and the bundled `std` modules. Each module has its own
page so you can browse it from the sidebar and keep the surrounding concepts
on screen.

Only public APIs are documented here. Compiler internals, runtime bridge
symbols, private helper functions, private struct fields, and implementation-only
handle types are excluded.

For a complete signature list generated directly from the bundled sources, see
the [generated standard library API](std/API.md).

For the file, wire, C ABI, and register layouts that sit behind these APIs, see
[persisted formats and ABI layouts](FORMATS.md).

Use the table below when you know the job but not the module. If you already
know the module, open it from the API Reference sidebar.

## Choose an API

| I want to... | Page |
| --- | --- |
| Print, assert, inspect strings, or use prelude containers | [Language and prelude](std/PRELUDE.md) |
| Change the allocator used by the standard library | [std.alloc](std/ALLOC.md) |
| Format a value into a fixed buffer | [std.fmt](std/FMT.md) |
| Use shared embedded hardware contracts or MMIO | [std.embedded](std/EMBEDDED.md) |
| Write test assertions | [std.testing](std/TESTING.md) |
| Search, sort, or mutate slices | [std.slice](std/SLICE.md) |
| Work with fixed-width vectors | [std.simd](std/SIMD.md) |
| Convert fixed-width integers to or from bytes | [std.binary](std/BINARY.md) |
| Read or write a byte stream | [std.io](std/IO.md) |
| Parse or write JSON | [std.json](std/JSON.md) |
| Inspect UTF-8 or encode and decode hexadecimal text | [std.encoding](std/ENCODING.md) |
| Open files or inspect directories | [std.fs](std/FS.md) |
| Join or inspect paths | [std.path](std/PATH.md) |
| Read environment variables or run a child process | [std.process](std/PROCESS.md) |
| Measure elapsed time or sleep | [std.time](std/TIME.md) |
| Use scalar math functions | [std.math](std/MATH.md) |
| Compute a digest or HMAC | [std.crypto](std/CRYPTO.md) |
| Load typed configuration | [std.config](std/CONFIG.md) |
| Emit metrics or trace spans | [std.telemetry](std/TELEMETRY.md) |
| Run work on another thread | [std.thread](std/THREAD.md) |
| Protect shared state or use atomics | [std.sync](std/SYNC.md) |
| Share an owned value between threads | [std.own](std/OWN.md) |
| Understand the compiler contract | [Compiler contract](COMPILER_CONTRACT.md) |

## How to read the API

Every module page uses the same sections:

| Section | What it lists |
| --- | --- |
| `Types` | Key structs, enums, protocols, and public fields. |
| `Static functions` | Functions called through a module or type, such as `std.fs.read<string>` or `AtomicI32.init`. |
| `Instance methods` | Functions called on a value, such as `file.close()` or `task.join()`. |
| `Errors` | Public error types and status values. |
| `Example` | A short working example of the module. |

Cyna API names follow the same rules as the rest of the language:

- `T!E` means the call can return a value of type `T` or fail with error `E`.
- `?T` means an optional value; `none` is the empty case.
- `&T` is a borrow, `[]T` is a slice, and `[]const T` is a read-only slice.
- A value described as owned must be closed, consumed, or dropped according to
  its type.
- A borrowed value remains valid only while its source is alive.

Import either the module or the names you need:

```cyna
import std.fs;
import { join } from std.path;
```

The bundled package manifest decides which modules exist for a target. If a
module is unavailable, the compiler rejects the import before linking.

## Module availability

The installed package manifest is authoritative. These are the bundled target
groups at the current release:

| Modules | Available on |
| --- | --- |
| `std.prelude`, `std.alloc`, `std.fmt`, `std.io`, `std.slice`, `std.binary`, `std.json` | macOS arm64, Linux x86-64, Windows x86-64, and bundled freestanding targets |
| `std.testing` | The same targets except Windows x86-64 |
| `std.crypto`, `std.fs`, `std.encoding`, `std.path`, `std.time`, `std.math`, `std.process`, `std.telemetry`, `std.sync` | macOS arm64, Linux x86-64, and Windows x86-64 |
| `std.config`, `std.thread`, `std.own` | macOS arm64 and Linux x86-64 |

`std.embedded` provides shared architecture primitives, MMIO register access,
and HAL contracts. Its modules declare supported targets individually. Concrete
SoC, board, and driver packages live under `packages/hal`; the FE310 SoC package
is the first example. `std.fmt` writes text into caller-provided buffers, so
formatting does not require a heap or an output device.

A module can be implemented on a target and still be omitted from a particular
distribution. Check the manifest installed with your compiler when portability
matters.

## Related references

- [Runtime and standard library](RUNTIME.md) explains the two-layer linking
  model and C interop.
- [Persisted formats and ABI layouts](FORMATS.md) describes manifests,
  lockfiles, caches, C layouts, wire data, and register maps.
- [Language spec](SPEC.md) defines imports, ownership, and ABI rules.
- [Concurrency](CONCURRENCY.md) defines thread, task, and synchronization
  execution boundaries.
