# Cyna 0.10.0 release notes

Cyna 0.10.0 adds short floating-point types, SIMD support, and the first
debugger milestone.

## Highlights

- `f16` and `bf16` are available as native scalar types with checked
  conversions and representation-preserving casts.
- `std.math` provides hosted scalar math for `f16`, `bf16`, `f32`, and `f64`.
- SIMD vectors, masks, lane operations, reductions, and vector math are
  available in the standard library.
- Native debugging supports DWARF manifests, stepping, variables, composites,
  optimized programs, and attach workflows.
- The standard library and compiler documentation now include the new numeric,
  SIMD, and debugger APIs.

## Upgrade notes

- Rebuild native programs with Cyna 0.10.0.
- Review conversions involving `f16` and `bf16`. Mixed short-float arithmetic
  requires an explicit cast.
- Refresh package lockfiles when a package depends on the updated standard
  library.

See [0.9.4 release notes](RELEASE_0_9_4.md) for the previous release.
