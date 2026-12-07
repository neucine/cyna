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

Examples include:

- `string`, slices, `[:]T`, `[;]T`, optionals, error unions, and tuples.
- Operators and conversions that must have exact language meaning.
- Builtin members such as `string.from`, which the compiler recognizes as a
  builtin method rather than a callable intrinsic.

A builtin has no body and no module you can import it from. The compiler owns
its meaning, checking, and lowering.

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

Typical intrinsics cover printing and assertions, value equality, owned-value
construction, interpolation, slice swapping, and hosted concurrency primitives.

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

Examples include `@intrinsic`, `@abi`, `@link.import`, `@syntax.*`, and the
`@concurrency.*` contracts. The compiler reads them during parsing, semantic
analysis, lowering, or code generation. They do not create a public call surface
by themselves.

Attributes are not a general extension mechanism for application code. Keep the
set small, and prefer a plain function or a `std` declaration when the same
contract can be stated without metadata. The attribute set will be redesigned
in a later work; this page describes the current boundary, not a stability
promise for individual attributes.

## Related pages

- [Language specification](spec.md) defines builtin types and language rules.
- [Runtime and standard library](runtime.md) explains linking and C interop.
- [Standard library and runtime API](std-runtime-api.md) lists the public API.
- [Generated standard library API](std-api.md) lists every public signature.
