# Cyna 0.9.0 preview release notes

Cyna 0.9.0 is a preview of the frozen v1 language and toolchain surface. It is
the release qualified by R03. It is not the `1.0.0` stability promise: source,
API and ABI compatibility is best effort, with migration notes, until the
stable release.

## What this release contains

- The frozen target, standard library, CLI, manifest/lock, migration and C ABI
  catalogs.
- macOS arm64 and Linux x86_64 as supported tier 1 hosts.
- The completed 0.x migration path, including removal of prefix `try` and the
  renamed standard-library functions.
- Passing downstream workloads for Cava, Cory, Tensor, Affon, Lightcept, Neiv,
  Weiv and Hao on their promised targets.

## Migration from 0.8.0

- Follow the [0.x to 1.0 migration guide](MIGRATION_0_X_TO_1_0.md).
- Replace removed standard-library names with their current forms.
- Rebuild native programs and refresh package lockfiles with Cyna 0.9.0.

## Known limits

- `cyna fmt src ui --check` still reports the same formatting differences in
  the Lightcept workload. They are present with the 0.8.0 control too.
- Tensor's Linux C ABI smoke needs `-Wno-incompatible-pointer-types` because
  the emitted header spells `int64_t` as `long long`. Layout and calling
  convention agree on that target.
- Neiv's M1 harness is macOS-only. Hao's full embed smoke needs Homebrew
  `curl` and `libffi`.
- The LG-49 image qualification inputs are still absent.
- macOS links warn that bundled runtime objects were built for a newer macOS
  point release and that `libLTO.dylib` is absent. Both warnings are
  non-fatal.

## Next

After 0.9.0, the planned post-v1 features are explored through separate
proposals, then the compiler and toolchain receive a hardening pass. The next
release target after that is `1.0.0-alpha`.

See [0.8.0 release notes](RELEASE_0_8_0.md) for the previous release.
