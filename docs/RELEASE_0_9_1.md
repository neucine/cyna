# Cyna 0.9.1 release notes

Cyna 0.9.1 is a patch release on the 0.9.0 preview. It completes the
compiler-side host performance work and removes a verifier slowdown that made
large package graphs look stuck. There are no breaking language changes.

## Compiler performance

- Copy and drop of optional, result, and union containers with plain payloads
  now use direct loads and stores. Descriptor callbacks are skipped for plain
  dense and sparse elements, so `[:]?i32` and `List<?i32>` take the direct
  path, while `[:]?string` and `List<?string>` keep the callback.
- SIR verification builds a binding index once per module instead of
  rescanning every function for each lookup. This removes the quadratic path
  that stalled the Tensor package graph.
- The effect path no longer emits an empty inline-asm marker, so LLVM can
  infer `memory(none)` and `memory(argmem: write)` where the code allows it.
  Calls to unknown external functions still receive no memory attribute.
- Internal functions with a single call site are marked `alwaysinline`, which
  lets whole-program builds inline compact helpers into their caller.
- Checked `+`, `-`, and `*` now use LLVM overflow intrinsics. The defined
  overflow behavior stays visible to the optimizer instead of being hidden
  behind an opaque operation.
- `[:].capacity()` reports the allocated slot count. `List` now reads its
  capacity from the slice carrier instead of maintaining a second copy.

## Build controls

- `build.cross_module` accepts `auto`, `off`, `single`, or `lto`, and
  `cyna build --cross-module` selects it for one build. `auto` keeps debug
  builds partitioned and emits host release executables as one LLVM module.
  `lto` forces ThinLTO when the toolchain provides a matching `libLTO.dylib`.
- `build.opt` accepts `release-fast` for `-O3`. `build.features` passes
  target features such as `"+avx2"`, and `build.vectorize` (or
  `cyna build --vectorize`) attaches loop vectorization hints to eligible
  loops.
- `build.lto` and `build.single_module` still parse as deprecated aliases.
- `cyna build --emit-facts` dumps per-function optimization facts, including
  parameter and read-only counts, total and unknown calls, copy and drop
  shapes, single-call-site status, and `alwaysinline`.

## Runtime and tooling

- `CYNA_ALLOC_STATS=1` prints an allocation summary when the program exits.
  Use it for attribution, not for timing, because tracking changes allocator
  layout and speed.
- The benchmark runner accepts `--baseline` to compare against an earlier JSON
  result and `--alloc-stats` to record allocation counts. Its alternating A/B
  mode compares two compilers or two build settings in one run.
- CI and release scripts read the LLVM version from `src/build/model.zig`.

## Upgrade notes

- No source migration is required from 0.9.0.
- Rebuild native programs and refresh package lockfiles with Cyna 0.9.1.
- ThinLTO needs a matching `libLTO.dylib`. `auto` avoids that dependency for
  executables and remains the default.

## Known limits

- ThinLTO missed the four-way unrolling that whole-program emission applies to
  the measured indexed scan loops. `auto` therefore keeps whole-program
  emission for executables, and `lto` is the opt-in for binary size, link size,
  or library targets.
- On the bundled LLVM 22 toolchain, `checked_arithmetic` remains behind the
  Rust control. The accepted LLVM 23 bundle closes that gap.
- Linux executable linking and the published `libLTO.dylib` digest are checked
  by the release pipeline, not by a local macOS build.

See [0.9.0 release notes](RELEASE_0_9_0.md) for the previous release.
