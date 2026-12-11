# Persisted formats and ABI layouts

This page lists the file, wire, and memory layouts that cross a lasting
boundary in Cyna. That includes project files, package and build metadata, C
ABI types, JSON and binary data, time values, telemetry callbacks, and
memory-mapped registers.

The catalog describes the v1 behavior in this repository. It is not a promise
that the compiler's private memory layout is a file format. When a value needs
to outlive one process or compiler build, use an explicit format from this page
or define a versioned format of your own.

## Stability rules

The public Cyna API is the source-level surface documented in
[STD_RUNTIME_API.md](std-runtime-api.md) and the generated
[standard library API](std-api.md). Public names, method signatures, ownership
rules, and documented error cases are compatibility-bearing. Normal `struct`,
`union`, `class`, container, `string`, slice, and error-union memory layouts are
not.

The boundaries have different guarantees:

| Surface | Compatibility rule |
| --- | --- |
| Public Cyna functions, methods, types, and error cases | Source-level API. Use this documentation and the generated signature list as the reference. |
| `cyna.toml`, `cyna.lock`, and `[module]` entries | Public project files with the documented keys. Unsupported manifest categories are rejected. The version strings used by the resolver are exact strings, not semver ranges. |
| C ABI types (`c struct`, `c union`, `c enum`, `flags`, `c_*`) | Field order and enum values are declaration contracts. Sizes, padding, alignment, and calling convention come from the target C ABI. |
| JSON, `std.binary`, UTF-8 text, and `WallTime` | Explicit wire values. JSON is RFC 8259 JSON; binary integers have a named byte order; `WallTime` is a seconds-and-nanoseconds pair. |
| Telemetry callbacks | Public metric and span enum codes. No byte-level telemetry wire format is defined here. |
| SoC register maps | Hardware-specific. Treat the SVD, vendor reference, package version, and generated source as the source of truth. |
| `.cyna-cache` entries and private runtime bridge symbols | Internal, versioned, and rebuildable. Do not read or write them as application data. A format-magic change makes the entry a cache miss. |

Private runtime `cyna_rt_*` symbols and the `pub extern c` declarations used by
`std` to call its native shims are implementation details. They are not a stable
user ABI. Add a public `std` wrapper instead of binding to one of them.

## Project and package files

### `cyna.toml`

The project manifest is a TOML-shaped declarative file. The current supported
surface is the one listed in [BUILD.md](build.md), not arbitrary TOML:

```toml
name = "hello"
version = "0.1.0"
src = "src"
type = "exe"
entry = "src/main.cy"

[dependencies]
util = { path = "../util", version = "0.2.0" }

[build]
target = "native"
opt = "debug"
emit = ["elf", "bin"]

[link]
libs = []
search_paths = []
script = ""
entry_symbol = ""

[c]
sources = []
include_paths = []
flags = []

[asm]
sources = []
include_paths = []
flags = []
```

Root keys are `manifest_version`, `name`, `version`, `src`, `type`, and
`entry`. `manifest_version` is optional and defaults to `1`; another version
is rejected. `type` accepts `exe`, `staticlib`, and `sharedlib`. `[build]`
keys are `target`, `cpu`, `opt`, `emit`, and `leak_check`. `[link]` keys are
`libs`, `search_paths`, `script`, and `entry_symbol`. `[c]` and `[asm]` each
accept `sources`, `include_paths`, and `flags`.

Dependencies accept a quoted local path, or an inline table with `path`,
`version`, `registry`, and `url` fields. `version` is compared as an exact
string where a lock entry is involved.

Packages add repeated module tables:

```toml
name = "std"
version = "0.1.3"
src = "src"

[[module]]
name = "std.json"
path = "std_json.cy"
targets = ["aarch64-apple-darwin", "x86_64-unknown-linux-gnu"]
c = []
autoload = false
```

Every module needs `name`, `path`, and a non-empty `targets` list. `c` names
the module's native sources, and `autoload = true` loads the module without an
explicit import. An installed package is copied under
`~/.cyna/packages/<package>/<version>/` with the manifest stored as
`manifest.toml`.

### `cyna.lock`

`cyna install` writes `cyna.lock` beside the project manifest. The file is
parsed line by line and has one section per dependency:

```toml
lock_version = 1

[dependency.hal_st_stm32_u575]
package = "hal_st_stm32_u575"
version = "0.1.9"
```

Recognized fields are `package`, `version`, `registry`, and `url`. `version` is
required. `package` defaults to the dependency key when a section omits it, but
the writer always emits it. `registry` and `url` are written only when the
dependency uses that source. Blank lines and lines beginning with `#` are
ignored.

`lock_version = 1` is required in newly written files. A lock without the
header is read as schema 1 and is rewritten by the next install. Another
version is rejected.

For registry and URL dependencies, the loader requires a matching lock entry.
The manifest version, registry, and URL must match the locked values, and the
exact package version must already be installed. Local path dependencies still
appear in the generated lock file but resolve from their path.

### Installed distribution manifests

The installed distribution uses three small manifest types. All values are
quoted strings unless noted.

| File | Keys |
| --- | --- |
| `~/.cyna/<compiler-version>/manifest.toml` | `kind = "distribution"`, `version`, `host`, `bin`, `llvm`, `packages`, `targets` |
| `~/.cyna/<compiler-version>/llvm/bundle.toml` | `id`, `version`, `family`, `host`, `compiler`, `archiver`, optional `linker` and `objcopy`, optional `libllvm` and `libclang_cpp`, `compiler_rt_builtins`, `resource_headers`, `provisioned_from` |
| `targets/<triple>/manifest.toml` | `kind = "target-support"`, `target`, `revision` (an integer), `provisioned_from`, `runtime_header`, `runtime_archive`, `std_archive` |

Each executable, archive, library, and header key has a matching `_sha256`
key. The loader checks the digest before using the payload. `provisioned_from`
is `artifact` for published distributions and may also be `compiler` for a
compiler-owned local manifest.

The target-support `target` must equal the requested triple, and `revision`
must equal the compiler's support revision. All currently published targets use
revision `1`. A mismatch is rejected rather than treated as a compatible
payload.

## Build and package cache

Project cache files live under `<project>/.cyna-cache/`. They are internal and
may be deleted by `cyna clean`. They are not package archives or a portable
exchange format.

### Cache envelope

Cache entries use the binary envelope in `src/build/cache_bundle.zig`:

```text
"cyna-cache-bundle-v1\n"
string metadata
u64 artifact_count                 (little-endian)
repeat artifact_count times:
    string name
    u64 mode                       (little-endian, at most 0o7777)
    string contents
sha256 of all preceding bytes
```

Every `string` is a `u64` little-endian byte length followed by that many raw
bytes. The trailing digest covers the magic, metadata, and every artifact.
Artifact names are logical roles such as `primary`, `link-metadata`, and
`llvm`.

The current entry types are:

| Cache location | Metadata format |
| --- | --- |
| `.cyna-cache/builds/<key>.meta` | `cyna-build-artifact-v3`, then the cache key, then `input <sha256> <path>` records |
| `.cyna-cache/llvm-modules/<key>.entry` | `cyna-llvm-artifact-v2`, then `runtime=0|1` and `std=0|1` |
| `.cyna-cache/native-objects/` | Metadata string `native-artifact-v2` with one `primary` artifact |
| `.cyna-cache/native-artifacts/` | The same bundle envelope for a cached native output |
| `.cyna-cache/linker-selections/` | The selected absolute linker path as metadata, with no artifacts |

The build key is domain-separated with `cyna-build-input-v4`; the LLVM key uses
`cyna-llvm-input-v3`. Keys include compiler identity and version, target, CPU,
optimization, output kind, cache-relevant options, and source or dependency
content. The build metadata repeats the path and SHA-256 of each input so a
source edit during compilation cannot restore stale output.

The binary envelope's magic and the individual metadata magic are separate
version gates. A different version is a cache miss; the compiler rebuilds the
entry. No cache format migration is promised.

### Static-library link metadata

A static library built by Cyna has a sidecar named
`lib<name>.a.cyna-link.toml`:

```toml
version = 2
dependencies = ["runtime", "std"]
```

The `dependencies` list names bundled archives that a consumer must also link.
The current parser accepts version `2` only; another version is rejected as an
unsupported target.

## Text and UTF-8

A Cyna `string` is always valid UTF-8. It is immutable and may share backing
storage. `string.from(bytes)` validates the input and returns `Utf8Error` for
the first malformed sequence. `string.bytes()` returns the exact UTF-8 bytes as
a read-only slice.

Use a byte slice or byte container for arbitrary binary data. Text file reads
that request a `string` validate the contents; byte reads do not. Hex decoding
accepts only complete pairs of ASCII hex digits, with no whitespace, separators,
or `0x` prefix.

## JSON

`std.json` reads and writes RFC 8259 JSON. The parser is strict:

- input is validated as UTF-8;
- comments, trailing commas, `NaN`, and `Infinity` are rejected;
- duplicate object keys are rejected;
- nesting is limited to 256 levels;
- trailing non-whitespace data is rejected.

The in-memory `Value` union is not a persisted format. A parsed `Number`
preserves the original spelling, including a fraction, exponent, or negative
zero. Integer and float accessors parse that spelling only when asked.
`is_integer` means the spelling contains no `.`, `e`, or `E`.

Objects preserve source order in `Object.members`, and `stringify` writes them
in that order. `stringify` uses a two-space indent by default and compact output
when `pretty` is `false`. It escapes quotes, backslashes, control characters,
and standard short escapes, and writes other control bytes as `\u00XX` with
uppercase hexadecimal digits.

## Binary integers

`std.binary` handles exactly two integer widths: `u16` and `u32`.

| Direction | Rule |
| --- | --- |
| `from_be` / `from_le` | Reads bytes 0..1 for `u16` or 0..3 for `u32`. Extra input bytes are ignored. A short input reports `BinaryError.truncated`. |
| `to_be` / `to_le` | Writes exactly two bytes for `u16` or four for `u32`. Any other `N` reports `BinaryError.truncated`. |

The format has no length prefix, type tag, checksum, or alignment. A caller
that stores these bytes must define those details separately.

## Wall time

`std.time.WallTime` is a C-layout record with this field order:

```text
seconds: i64        signed seconds since 1970-01-01T00:00:00Z
nanoseconds: u32    fraction in 0..999_999_999
```

The C shim declares the same pair as `int64_t seconds; uint32_t nanoseconds;`.
On the supported 64-bit C ABIs the structure is 16 bytes with 8-byte alignment,
including four bytes of tail padding. Use the target's C compiler or emitted
header if a consumer needs an exact size on another target.

The portable persisted form is the pair `(unix_seconds, unix_nanoseconds)`.
Do not store a raw memory dump: target padding is not data. `WallTime.unix`
rejects nanoseconds at or above one billion with `TimeError.invalid_time`.

`Instant` is monotonic and process-local. It has no public numeric epoch and is
not a persisted time format.

## C ABI layouts

Only declarations written with C ABI forms are C-layout types. `c struct` field
order follows the declaration, while padding, alignment, total size, and
by-value calling convention follow the target C ABI. `c_size_t` and `c_ulong`
are target C widths, not fixed-width aliases; `c_ulong` is 32-bit on Windows
x64 and 64-bit on the supported macOS and Linux 64-bit targets.

Ordinary `struct`, `union`, `string`, slices, containers, optionals, error
unions, and compiler result carriers are not C ABI types. Generate a header with
`cyna build --emit-c-header` instead of copying declarations by hand.

### Public and bridge-visible C structs

These are the C-layout records in the bundled standard library. The `raw` fields
are private handle carriers; use the public methods rather than reading or
writing them.

| Type | Fields in declaration order | Notes |
| --- | --- | --- |
| `RootAllocator` | `ctx: *c_void`, `alloc_fn`, `realloc_fn`, `free_fn` | Four pointer-sized fields. Callback signatures use C ABI parameters. |
| `File` | `raw: c_size_t` | One pointer-sized file handle. |
| `ArcHandle` | `raw: c_ulong` | Shared-reference handle; width follows C `unsigned long`. |
| `Mutex` | `raw: c_size_t` | One pointer-sized lock handle. |
| `Condvar` | `raw: c_size_t` | One pointer-sized condition-variable handle. |
| `SharedHandle` | `raw: c_size_t` | One pointer-sized shared-value handle. |
| `AtomicI32` | `raw: c_size_t` | Pointer-sized atomic storage handle. |
| `AtomicUsize` | `raw: c_size_t` | Pointer-sized atomic storage handle. |
| `AtomicBool` | `raw: c_size_t` | Pointer-sized atomic storage handle. |
| `TaskHandle` | `raw: c_ulong` | Task handle; width follows C `unsigned long`. |
| `TaskGroup` | `raw: c_ulong` | Task-group handle; width follows C `unsigned long`. |
| `ThreadId` | `raw: c_ulong` | Thread identifier. |
| `Thread` | `raw: c_ulong` | Owned thread handle. |
| `ThreadFailure` | `code: ThreadError`, `handle: Thread` | Retryable thread failure payload. |
| `ThreadOpRaw` | `settled: bool`, `code: ThreadError`, `handle: Thread` | Runtime join/detach result. Padding is target-defined. |
| `TaskJoinRaw` | `status: TaskStatus`, `result: *c_void` | Runtime join result. Padding is target-defined. |
| `TaskSpawnRaw` | `status: TaskStatus`, `handle: TaskHandle` | Runtime spawn result. |
| `TaskContext` | `raw: *c_void` | Invocation-local task context pointer. |
| `WallTime` | `seconds: i64`, `nanoseconds: u32` | Unix seconds plus nonnegative fraction. |

### Public integer-backed enums

These enums declare a 32-bit representation. The numeric values are the codes
used by public error/status APIs and by native bridge result records.

| Enum | Values |
| --- | --- |
| `ThreadError` | `unsupported=0`, `spawn_failed=1`, `join_failed=2`, `detach_failed=3` |
| `TaskStatus` | `ok=0`, `invalid=1`, `closed=2`, `no_memory=3`, `thread_failed=4`, `pending=5`, `cancelled=6`, `consumed=7` |
| `TaskGroupError` | `invalid_capacity=0`, `no_memory=1` |
| `SyncStatus` | `ok=0`, `invalid_handle=1`, `lock_failed=2`, `unlock_failed=3`, `destroy_failed=4`, `busy=5`, `wait_failed=6`, `signal_failed=7`, `broadcast_failed=8` |
| `MemoryOrder` | `relaxed=0`, `acquire=1`, `release=2`, `acq_rel=3`, `seq_cst=4` |
| `TimeError` | `unavailable=0`, `overflow=1`, `invalid_duration=2`, `invalid_time=3` |
| `IoError` | `read_failed=0`, `write_failed=1`, `limit_exceeded=2`, `invalid_count=3`, `no_progress=4`, `unavailable=5`, `invalid_buffer_size=6`, `unexpected_eof=7`, `buffered_data=8` |
| `FsError` | `not_found=0`, `permission_denied=1`, `already_exists=2`, `invalid_path=3`, `io_error=4`, `invalid_mode=5`, `invalid_utf8=6`, `cross_device=7`, `unsupported=8`, `is_directory=9`, `not_regular_file=10`, `not_directory=11`, `too_many_symlinks=12` |
| `FileKind` | `file=0`, `dir=1`, `symlink=2`, `other=3` |
| `ProcessError` | `not_found=0`, `permission_denied=1`, `invalid_argument=2`, `invalid_utf8=3`, `io_error=4`, `spawn_failed=5`, `wait_failed=6`, `pipe_not_configured=7`, `pipe_already_taken=8`, `output_limit_exceeded=9` |
| `Stdio` | `inherit=0`, `null=1`, `piped=2` |
| `PathError` | `incompatible_roots=0`, `unsupported_path=1` |
| `Utf8Error` | `invalid_leading_byte=0`, `invalid_continuation_byte=1`, `truncated_sequence=2`, `overlong_encoding=3`, `surrogate_code_point=4`, `code_point_out_of_range=5` |
| `SliceError` | `invalid_boundary=0` |
| `ParseError` | `invalid=0`, `overflow=1` |
| `BinaryError` | `truncated=0` |
| `CopyError` | `destination_too_small=0` |
| `FormatError` | `buffer_too_small=0` |
| `ConfigError` | `invalid_value=0`, `startup_locked=1`, `readonly=2`, `environment=3` |
| `Mutability` | `startup=0`, `runtime=1`, `readonly=2` |
| `std.json.Error` | `unexpected_end=0`, `invalid_token=1`, `invalid_escape=2`, `invalid_unicode=3`, `trailing_data=4`, `duplicate_key=5`, `depth_exceeded=6`, `invalid_utf8=7` |
| `HalError` | `unsupported=0`, `busy=1`, `timeout=2`, `invalid_config=3`, `bus=4`, `arbitration_lost=5`, `no_ack=6`, `overrun=7`, `underrun=8` |
| `MetricKind` | `counter=0`, `gauge=1` |
| `MetricUnit` | `count=0`, `bytes=1`, `nanoseconds=2` |
| `SpanKind` | `internal=0`, `server=1`, `client=2`, `producer=3`, `consumer=4` |
| `SpanStatus` | `unset=0`, `ok=1`, `err=2` |
| `AttributeKind` | `boolean=0`, `integer=1`, `float=2`, `text=3` |

Enums without an explicit represented type, including `HexError`, `Alignment`,
`Style`, `CopyIfExists`, `Ordering`, `Stability`, `TestError`, and `PinState`,
do not have a documented integer layout. Do not persist or send their ordinal
positions.

### Flags

`flags` values are bit masks with explicit representations:

| Type | Underlying type | Values |
| --- | --- | --- |
| `UnixMode` | `u32` | `owner_read=256`, `owner_write=128`, `owner_execute=64`, `group_read=32`, `group_write=16`, `group_execute=8`, `other_read=4`, `other_write=2`, `other_execute=1`, `setuid=2048`, `setgid=1024`, `sticky=512` |
| `OpenMode` | `u8` | `read=1`, `write=2`, `create=4`, `truncate=8`, `append=16`, `create_new=32` |

## Telemetry

`std.telemetry` does not define a byte-level exporter, JSON schema, or OTLP
payload. It calls a host-owned `Backend` with metrics, trace context, span
events, and attributes. The callback has Cyna function-pointer types, not a
portable C struct.

The stable numeric values for `MetricKind`, `MetricUnit`, `SpanKind`,
`SpanStatus`, and `AttributeKind` are listed above. Timestamps are signed
monotonic nanoseconds. `TraceContext` carries a 64-bit trace ID, a 64-bit span
ID, and a sampled flag. Attribute slices and text are borrowed only for the
duration of the callback; a collector that keeps them must copy the data.

If telemetry is written to disk or sent over a network, the exporter owns that
format and must version it. Do not write the in-memory callback records
directly.

## Memory-mapped registers

`std.embedded.mmio` provides address wrappers, not a register map:

| Wrapper | Available operations |
| --- | --- |
| `Reg<T, Raw>` / `Reg32<T>` / `Reg64<T>` | Read, write, typed read/write, raw-bit modify, set, clear, and update |
| `ReadOnlyReg<T, Raw>` | Typed and raw reads only |
| `WriteOnlyReg<T, Raw>` | Typed and raw writes only |
| `WriteOneToClearReg<T, Raw>` | Write a mask to clear flags; no read-modify-write API |

`read_raw`, `write_raw`, and their typed counterparts cast the stored address
to a `*volatile` pointer and access it directly. The compiler does not add
bounds checks, locking, fences, or device-specific sequencing. `modify_raw`
performs `(read & preserve_mask) | set_bits`. `update_raw_bits` and
`clear_raw_bits` are read-modify-write helpers for ordinary read/write
registers only; they are not safe for read-to-clear or write-one-to-clear
registers. The write-one-to-clear wrapper deliberately exposes no read.

`byte_write_view` and `byte_read_view` keep the same address but change the
access width. Use them only when the device manual permits an 8-bit access.
Packed register structs describe bit and byte layout; the `volatile` pointer
describes the access. Neither supplies ordering.

Concrete register maps live in hardware packages under
[`packages/hal`](../packages/hal), not in `std`:

| Package | Source of truth | Generated or checked form |
| --- | --- | --- |
| SiFive FE310 | [`fe310.svd`](../packages/hal/sifive/soc/fe310/svd/fe310.svd) | SVD-generated [`device.cy`](../packages/hal/sifive/soc/fe310/src/device.cy) |
| STM32U575 | [`STM32U575.svd`](../packages/hal/st/stm32/soc/u575/svd/STM32U575.svd), SHA-256 `375361b4fdca7f55987e187480e7ba2061dfcbea6baedb32e543b8c662ddb5d8` | SVD-generated [`device.cy`](../packages/hal/st/stm32/soc/u575/src/device.cy), filtered to the peripherals in use |
| AMD XCK26 | AMD Zynq UltraScale+ register reference | Hand-checked [`device.cy`](../packages/hal/amd/kria/soc/xck26/src/device.cy); no vendor SVD was available |
| QEMU AArch64 virt | QEMU board/device behavior | PL011 register access in [`uart.cy`](../packages/hal/qemu/bsp/aarch64_virt/src/uart.cy) |

The FE310 and STM32 files carry `Generated by tools/svdgen. DO NOT EDIT`
headers. Regenerate them with the commands in their package READMEs rather than
changing generated declarations by hand. Board packages such as
[`nucleo_u575zi_q`](../packages/hal/st/stm32/bsp/nucleo_u575zi_q) and
[`kr260`](../packages/hal/amd/kria/bsp/kr260) add pin routing, clocks, and
drivers; those choices are not part of the SoC register map.

## Compatibility checklist

When changing a persisted or ABI-visible value:

1. Keep public enum values and C field order compatible, or introduce a new
   API and header.
2. Re-emit the C header after any `c struct`, `c enum`, or `flags` change, and
   rebuild every C consumer against it.
3. Do not use a target cache from a different compiler version, target, CPU,
   or format magic.
4. Version any application-owned JSON, binary, or telemetry envelope yourself;
   Cyna's library formats do not add one for you.
5. Persist `WallTime` as seconds plus nanoseconds, not as a raw structure dump.
6. Treat SVD changes and generated register declarations as hardware package
   changes. Check the vendor document and regenerate the package.
