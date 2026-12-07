# Cyna 0.8.0 release notes

Cyna 0.8.0 expands generic type constraints, embedded and cross-target support, and the standard library. It also aligns compiler terminology with the language's value model.

## Language and compiler

- Closed generic constraints let a type parameter name the permitted concrete types. Check code that depends on a generic accepting types outside its declared set.
- The compiler now uses the same value and ownership terms as the language documentation in diagnostics and internal type handling.
- Module-qualified type paths have stricter parsing, including nested and generic type paths.
- `@concurrency.sendable` replaces `@concurrency.shareable`. The old spelling and `@shared_value` are rejected.
- Built-in declarations and intrinsic calls have a clearer boundary from the runtime and standard library.

## Targets and standard library

- AArch64 GNU/Linux is supported as a compilation target.
- Embedded support adds memory-mapped I/O and board definitions.
- Standard library function names have been aligned across modules. Check imports and calls when updating code that uses renamed functions.

## Migration notes

- Replace `@concurrency.shareable` and `@shared_value` with `@concurrency.sendable` where the type meets the attribute rules.
- Recheck calls to standard library functions whose names changed.
- Rebuild native programs with Cyna 0.8.0.

See [0.7.0 release notes](RELEASE_0_7_0.md) for the previous release.
