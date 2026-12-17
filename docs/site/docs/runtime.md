# Runtime and standard library

Cyna's runtime provides services that compiled code can call, including
allocation, string storage, and resource cleanup. The bundled `std` package
provides the APIs you use in source code. Import the modules you need and let
`cyna build` resolve their native library dependencies.

The public source-level API is listed in
[standard library and runtime API](std-runtime-api.md).

The compiler contract for builtins, intrinsics, and runtime symbols is described
in [compiler contract](compiler-contract.md).

## What is linked

An installed target support package provides `libcyna.a` for the runtime and
`libcyna_std.a` for the standard library's native code. When linking an
executable, the build selects the required archives for the target
automatically. The target may also require startup code.

If a required archive is missing, check the installed target support and
selected target. See [Toolchain](toolchain.md) for the installed layout.

## The `std` package

The prelude supplies common types such as `List<T>` and functions such as
`println` without an explicit import. Other modules can be imported by name.
Module availability depends on the build target. For example, filesystem APIs
require a hosted target with the corresponding module support.

`std` is shipped with the compiler distribution, so a normal project does not
need a separate dependency declaration or download for it. Other package
dependencies belong in `cyna.toml`; see [build](build.md).

## Allocation

Hosted programs start with a system root allocator. A freestanding program
must install a root allocator before its first allocation. See
[std.alloc](std-alloc.md) for setup and the
[language spec](spec.md#18-storage-lifetime-and-cleanup) for storage lifetime
and cleanup rules.

## C interop boundary

Public `extern c` and `export c` declarations use the target's C ABI types.
Adapt values such as `string`, owned buffers, and `T!E` results to explicit
C representations at that boundary. When exposing Cyna declarations to C,
use `cyna build --emit-c-header`. See the [C interop rules](spec.md#23-c-interop).
