# Migrating Cyna 0.8 source to 1.0

Cyna 1.0 is a breaking release from 0.8. The 0.8.0 release is the migration
baseline. If your source is older, follow the release notes for each earlier
version first.

V1 removes the old names and syntax listed here. It does not provide aliases,
warning-only spellings or a second way to express the same behavior. The
compiler names a replacement when one exists.

## Change language spellings

| 0.8 spelling | 1.0 spelling |
| --- | --- |
| `try value` | `value!` |
| `value as! Type` | `value as~ Type` |
| `@concurrency.shareable` | `@concurrency.sendable` |
| `@shared_value` | `@ownership.shared`, plus `@concurrency.sendable` when both contracts apply |
| `result<T, E>`, `.ok`, `.err`, result switches or patterns | `T!E`, `return`, `throw`, postfix `!`, `catch` |

Example:

```cyna
enum LoadError { missing; }

fn load(path: string): string!LoadError {
    return read_text(path)!;
}
```

The prefix form `try read_text(path)` no longer compiles. The postfix `!`
keeps the error in the function's `T!E` result.

## Keep ownership explicit in payload captures

An `is` or `switch` payload capture now follows the ownership of the tested
source instead of always making an owning copy. A borrowed source, including a
projected place read, gives a read-only alias. Plain and shared payloads keep
their normal copy behavior. Capturing an owned payload from owned storage now
moves it out of the source.

For example, this capture consumes `value`:

```cyna
var value: ?List<i32> = list<i32>();
if value is items {
    inspect(items);
}
value = replacement; // required before using value again
```

Use an explicit borrow when the source should remain available:

```cyna
if &value is items {
    inspect(items);
}
```

A projected place such as `holder.slot` already borrows; an extra `&` is not
required. Use `.clone()` when the branch needs an independent owned copy.
`take` still detaches the selected optional place and does not change these
capture rules.

## What the compiler reports

The command line names the removed spelling and the replacement:

```text
error[E-parse_syntax]: `as!` is no longer supported; write `value as~ Type`
error[E-parse_syntax]: prefix `try` is no longer supported; write `value!` after the fallible expression
```

## Rename standard-library calls

| Old call | 1.0 call |
| --- | --- |
| `std.encoding.hex_encode` | `std.encoding.encode_hex` |
| `std.encoding.hex_decode` | `std.encoding.decode_hex` |
| `std.utf8.first_error` | `std.encoding.utf8_first_error` |
| `std.mem.*` byte-slice helpers | `std.slice.*` |
| `std.fs.mkdir` | `std.fs.make_dir` |
| `std.fs.rmdir` | `std.fs.remove_dir` |
| `std.fs.ls` | `std.fs.list_dir` |
| `std.fs.read_file` | `std.fs.read<string>` |
| `std.fs.read_bytes` | `std.fs.read<[:]u8>` |
| `std.fs.write_file` | `std.fs.write<string>` |
| `std.fs.write_bytes` | `std.fs.write<[]const u8>` |
| `std.fs.DirEntryKind` | `std.fs.FileKind` |
| `std.json.Value.null_value` | `std.json.Value.null` |
| `std.json.Object.find` | `std.json.Object.find_index` |
| `Eq`, `eq` | `Equal`, `equal` |
| `std.io.install_writer` | `std.io.install_stdout_writer` |
| `AtomicI32.deinit` and matching atomic methods | `destroy` |
| `std.math.sqrt_f64` | `std.math.sqrt<f64>` |
| `std.math.pow_f64` | `std.math.pow<f64>` |

Time has a value-type API instead of raw nanosecond helper names:

| Old helper | 1.0 form |
| --- | --- |
| `now_ns` | `Instant.now` or `WallTime.now` |
| `sleep_ns`, `sleep_ms` | `std.time.sleep(Duration...)` |
| `elapsed_ns`, `elapsed_ms` | `Instant.elapsed` or `Instant.duration_since` |
| `ns_to_ms`, `ms_to_ns` | `Duration` constructors, `total_milliseconds` or `nanoseconds` |

The `compute_core` package alias may remain only while migrating a 0.x
project. The 1.0 package and import name is `tensor`.

## Update packages

V1 resolves exact versions only. Replace ranges, `latest` and wildcards with
an exact version.

`manifest_version` is optional and defaults to `1`. You do not need to add it
to an existing manifest; `cyna install` rewrites only `cyna.lock`.

```toml
manifest_version = 1

[dependencies]
util = { path = "../util", version = "1.2.3" }
core = { registry = "central", version = "2.0.0" }
```

A declared local path always wins over an installed package with the same
version. If the path is missing, the build fails instead of silently using
the installed copy.

Run:

```sh
cyna install
```

New lock files contain:

```toml
lock_version = 1

[dependency.util]
package = "util"
version = "1.2.3"
```

An older lock file without `lock_version` is read as version 1 and is
rewritten by the next `cyna install`.

## Targets and modules

V1 promises two stable hosted targets: native macOS arm64 and native Linux
x86_64. `cyna build` can emit cross-target and freestanding artifacts, but
`cyna run` and `cyna test` execute only on a supported native host. Other
targets are preview or experimental and do not inherit the stable hosted-std
promise.

The stable std split is core plus hosted modules. Core modules work on the
supported freestanding rows. Hosted modules such as `std.fs`, `std.process`,
`std.time` and `std.thread` require a supported hosted target. Preview modules
may change or be removed without a source-compatibility promise.

## Check the result

On a supported native host, run:

```sh
cyna check .
cyna test .
```

`cyna run` and `cyna test` stay native-host operations. Cross-target builds
use `cyna build` with the target named in the manifest or build options.

The full catalog of removed spellings and evidence is maintained in the
project's v1 migration catalog. V1 does not use a general source rewriter:
the compiler diagnostics and this guide are the supported migration path.

## What v1 does not promise

- 0.x source is not promised to compile unchanged. This guide is the
  supported upgrade path.
- There is no native Cyna object, library or runtime ABI. Rebuild native Cyna
  artifacts when the compiler distribution changes.
- Dependency versions must be exact. Ranges, `latest` and wildcards are not
  resolver features.
- Human diagnostic wording, formatter byte output, compiler caches and
  internal intermediate representations are not stable.
