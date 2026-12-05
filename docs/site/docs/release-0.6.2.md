# Cyna 0.6.2 release notes

Cyna 0.6.2 makes shared ownership a package-level contract, adds package-root
imports, and documents public APIs from source comments.

## Language and compiler

- `@ownership.shared` now works with any non-generic, single-field handle type
  that implements `std.prelude.SharedHandle`. The protocol supplies the handle
  type and the `retain` and `release` functions used for copies and cleanup.
- The compiler no longer has a built-in Tensor type or Tensor-specific shared
  ownership runtime. The Tensor package defines its own shared handle instead.
- Declared package dependencies can be imported through the package root, such
  as `import tensor as compute;`. Package-root imports keep their package
  identity, even when another package uses the same short name.
- `///` and `//!` documentation comments attach to declarations, fields,
  cases, methods, and modules. The language server shows them on hover.
- `cyna doc` renders public API documentation as Markdown.

## Shared ownership

The standard library defines `std.prelude.SharedHandle`:

```cyna
pub protocol SharedHandle {
    type Handle;
    fn retain(handle: Handle): Handle;
    fn release(handle: Handle): void;
}
```

`Arc` now uses a dedicated `ArcHandle` type that implements the protocol.
Packages can use the same contract without a compiler-owned type or a
`tensor-abi` manifest capability.

## Migration notes

- Remove `tensor-abi` from package manifests.
- Import Tensor through the package root and use the Tensor package’s shared
  handle type. Programs no longer use the compiler’s built-in Tensor.
- A type marked `@ownership.shared` must be non-generic, contain exactly one
  handle field, and implement `SharedHandle`. The field type must match the
  protocol’s `Handle` associated type.
- Rebuild native programs with Cyna 0.6.2.

See [0.6.1 release notes](release-0.6.1.md) for the previous release.
