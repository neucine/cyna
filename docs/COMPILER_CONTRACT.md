# Compiler contract: builtins, intrinsics, runtime, and std

Cyna has four layers. Each layer has one job, and the direction of dependency
is deliberate.

```text
user code -> std -> intrinsic -> runtime
```

`std` is the public library. An intrinsic is the compiler's escape hatch for
work that ordinary Cyna code cannot express or cannot express without cost.
The runtime is native implementation code behind those intrinsics. Builtins are
the parts of the language the compiler owns directly.

## Builtins

A builtin is a language surface, not a library function. Builtin types and
operations are understood by the compiler without a normal `.cy` declaration.

The compiler's closed builtin type and method catalog is in
`src/compiler/builtin.zig`. It contains these receiver types and methods:

| Type | Builtin methods |
| --- | --- |
| `string` | `len`, `is_empty`, `bytes`, `starts_with`, `ends_with`, `contains`, `find`, `rfind`, `slice`, `try_slice`, static `from` |
| `[:]T` (dense storage) | `len`, `clone`, `clear`, `push`, `reserve`, `pop` |
| `[;]T` (sparse storage) | `len`, `clear`, `contains_index`, `indices`, `insert`, `take` |
| `[]T` / `[]const T` (slice) | `len` |
| owned value | `ptr`, `leak` |

Other builtins are language syntax rather than entries in that method catalog:
`i1` through `i64`, `u1` through `u64`, `isize`, `usize`, `f32`, `f64`,
`bool`, `char`, `void`, `string`, C scalar types, pointers, borrows, slices,
optionals, error unions, tuples, operators, literals, and conversions. The
[language specification](SPEC.md) defines their rules.

The compiler also classifies `print`, `println`, `eprint`, `eprintln`, and
`assert` as language builtins. Their declarations use `@intrinsic` in
`std.prelude`, so they also appear in the intrinsic list below.

Builtin types and methods have no ordinary `.cy` implementation or importable
module. The compiler owns their meaning, checking, and lowering. The five
callable language builtins above have declarations in `std.prelude`.

## Intrinsics

An intrinsic is a bodyless function declared in compiler-owned `.cy` source:

```cyna
@intrinsic("interpolate_into")
fn interpolate_into(dest: []u8, text: string): usize ! FormatError;
```

The declaration gives the operation a normal `Decl` identity, a real signature,
and a place in the library that uses it. Calls are resolved from that
declaration, not by matching a function name. The compiler checks the exact
signature before lowering the call.

Intrinsics are a deliberately narrow set. Add one only when a plain function
cannot do the job, or when a plain function would add cost the language promises
not to add. An intrinsic may lower directly to compiler output, or it may call a
runtime function.

The complete named `@intrinsic` catalog in `src/compiler/intrinsics.zig` is:

| Declaring module | Intrinsic names |
| --- | --- |
| `std.prelude` | `print`, `println`, `eprint`, `eprintln`, `assert`, `value.eq`, `owned_from_raw`, `interpolate` |
| `std.fmt` | `interpolate_into` |
| `std.slice` | `slice_swap` |
| `std.sync` | `sync_share` |
| `std.own` | `arc_new` |
| `std.thread` | `spawn`, `task_group_spawn`, `task_group_spawn_context`, `task_context_spawn`, `task_result_take` |

The same registry also has compiler-known syntax hooks (`index`, `index_set`,
`iter`, `iter_has_next`, `iter_next`, and `iter_item`) and the
`embedded.task.spawn` contract. These are not named `@intrinsic` declarations.

## Runtime

The runtime is the native C implementation behind compiler-lowered operations.
It supplies allocation, failure handling, bounds checks, string helpers,
formatting helpers, and other pieces that need a concrete target implementation.

Runtime entry points use the `cyna_rt_*` prefix. They are private implementation
details:

- Application code must not declare them with `extern c`.
- `std` must not expose them as public API.
- Compiler lowering and trusted package-native glue may call them.

Runtime symbols are not a stable ABI for users. Add a public wrapper in `std` if
users need the operation.

## Standard library

`std` is the public library layer. It is written in Cyna, with package-native C
where a target interface requires C. Its public API is ordinary Cyna:
functions, types, protocols, and methods with normal ownership and error rules.

The boundary is:

- User code calls `std` or uses builtin language surfaces.
- `std` may declare private intrinsics and call private package-native helpers.
- Intrinsic lowering may call the runtime.
- The runtime does not define public language API.

`std` chooses an intrinsic only when normal Cyna code cannot provide the
operation. If a plain function can do the work without a hidden cost, the plain
function belongs in `std` instead.

## Attributes

Attributes are `@name(...)` annotations attached to declarations. They are
compiler metadata, not calls that execute at runtime. A declaration still needs
a valid signature, visibility, and ownership rules; an attribute only tells a
compiler phase how to read or lower that declaration.

The parser accepts these attributes:

| Attribute | Purpose |
| --- | --- |
| `@abi("c")` | Use the C calling convention. |
| `@link.import("symbol")`, `@link.export("symbol")` | Name an imported or exported C symbol; the symbol argument is optional. |
| `@asm.export("symbol")` | Export an assembly-visible symbol; the symbol argument is optional. |
| `@intrinsic("name")` | Bind a compiler-owned declaration to a named intrinsic. |
| `@concurrency.isolated`, `@concurrency.sendable`, `@concurrency.trusted_extern` | Declare concurrency boundaries and trusted external calls. |
| `@ownership.owned`, `@ownership.shared` | Declare ownership contracts. |
| `@syntax.index`, `@syntax.index_set` | Bind indexing and indexed assignment. |
| `@syntax.iter`, `@syntax.iter_has_next`, `@syntax.iter_next`, `@syntax.iter_item` | Bind iteration operations. |
| `@syntax.slice_view`, `@syntax.sequence_literal` | Bind slice views and sequence literals. |

The compiler reads them during parsing, semantic analysis, lowering, or code
generation. They do not create a public call surface by themselves.

Attributes are not a general extension mechanism for application code. Keep the
set small, and prefer a plain function or a `std` declaration when the same
contract can be stated without metadata.

## Related pages

- [Language specification](SPEC.md) defines builtin types and language rules.
- [Runtime and standard library](RUNTIME.md) explains linking and C interop.
- [Standard library and runtime API](STD_RUNTIME_API.md) lists the public API.
- [Generated standard library API](std/API.md) lists every public signature.
