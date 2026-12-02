# Cyna 0.6.0 release notes

Cyna 0.6.0 is a broad standard-library release. It replaces several narrow
helpers with clearer protocol-based APIs, expands hosted filesystem, process,
time, and byte-stream support, and finishes the planned `std.mem`,
`std.utf8`, and `std.fmt` API consolidation.

## Language and compiler

- `string` follows a valid UTF-8 contract. Checked byte construction,
  character-safe slicing, and Unicode scalar iteration now share that rule.
- Protocol methods may omit a receiver. Explicit type-subject calls and
  `Subject::Protocol.method(...)` qualification select protocol methods
  through declared bounds or concrete conformances.
- Interpolation resolves user-defined `ToString` values and supports width,
  alignment, integer bases, and fixed-point float precision.
- Compiler analysis and native builds have additional fast-path and cache
  coverage while preserving full semantic verification.

## String conversion and formatting

- Added the `FromString` and `ToString` protocols.
- Added `std.parse.parse<T>(text)` for generic `FromString` dispatch.
- Builtin integer parsing accepts strict base-10 input, reports invalid syntax
  and overflow separately, and supports every common signed and unsigned width.
- Added builtin `ToString` implementations for strings, booleans, common
  integers, `f32`, and `f64`.
- Interpolation does not perform JSON, HTML, or shell escaping. Callers remain
  responsible for encoding structured output.
- `std.fmt` now exposes one caller-buffer API:
  `format<T>(dest, value, spec?)`. It replaces `into` and `into_formatted`.

## Standard library

- Added `std.slice` for generic search, sorting, swapping, binary search, and
  byte mutation. `std.mem` is retired.
- Added `std.binary` for fixed-width byte-order conversion.
- Renamed `std.utf8` to `std.encoding`, where UTF-8 validation and strict
  lowercase hexadecimal conversion now live.
- Expanded `std.io` with `read_exact`, standard input/output/error channels,
  `eprint`, `eprintln`, and owning buffered readers and writers with explicit
  flush, close, and inner-stream recovery.
- Expanded `std.fs` with open flags, shorter public names, rename, removal,
  copy, metadata, permissions, canonicalization, and incremental directory
  walking.
- Added `std.path.normalize` and `std.path.relative` with explicit Unix and
  Windows separator, root, parent, and trailing-separator rules.
- Expanded `std.process` with environment queries, command builders,
  status-only `run`, byte-based `run_with_output`, and owned pipes for running
  programs.
- Added typed `std.time` durations, monotonic instants, wall time, and typed
  sleeping.
- Added `Equal` and `Order` protocols and moved generic slice operations to
  `std.slice`.
- Added payloadless JSON `Value.null`.

## Embedded packages

- Shared architecture, MMIO, and HAL contracts now live under `std.embedded`.
- Concrete FE310 SoC and QEMU AArch64 virt board support remains in separate
  packages under `packages/hal`.

## Migration notes

- Replace `std.mem` calls with `std.slice`.
- Replace `std.utf8` imports with `std.encoding`.
- Replace `std.fmt.into` and `std.fmt.into_formatted` with
  `std.fmt.format`.
- Treat `string.from(bytes)` as fallible and use `try_slice` when a string
  boundary check may fail.
- Implement `ToString` for custom values before using them in interpolation.

See [0.5.5 release notes](release-0.5.5.md) for the previous release.
