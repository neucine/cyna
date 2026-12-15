# Cyna 0.9.2 release notes

Cyna 0.9.2 is a patch release on the 0.9.0 preview. It improves
standard-library performance, adds safer configuration and process APIs, and
completes fixed-array defaults through the `Default` protocol.

## Standard-library performance

- `Set` and `Map` use hash indexes for lookup and resizing. Indexed reads and
  direct map iteration borrow values. `Map` key and value snapshots allocate
  only for live entries, and `List.clone()` sizes its copy to the stored
  elements instead of unused capacity.
- `std.config` indexes settings by identity and stores each active value in its
  `Setting`. `get()` reads that value directly without an environment lookup or
  lock, and strings share their immutable backing storage without copying.
- `CommandBuilder` now moves argument and environment values into the command
  instead of cloning them. `std.process.args()` caches the process arguments
  and returns a borrowed view.
- JSON processing, formatting, disabled telemetry, hex encoding, and
  `read_to_end` avoid unnecessary copies and rescans.

## Fixed-array defaults

- Empty fixed-array construction (`[N]T []` and contextual `[]`) now calls the
  `Default` protocol for each element. Zero-valued built-ins are initialized as
  one block, and other element types are constructed once per slot.
- The prelude implements `Default` for the common numeric types, `bool`,
  `char`, and `string`. Optional values default to `none`, and nominal types
  opt in with an ordinary implementation.

## Runtime and APIs

- `std.config` now uses schema-based `load()` and `refresh()` calls with
  `Setting<T>` values. A load activates every setting together or leaves the
  previous values unchanged.
- `std.process` replaces the `Env` wrapper with `getenv()`, `setenv()`,
  `unsetenv()`, `clear_environment()`, and `environment()`.
- `Set<T>` and `Map<K, V>` require `Equal & Hash` keys so their hash indexes
  remain consistent. Equal keys must produce the same hash.
- Telemetry backends are enabled by default, so disabled backends take a
  callback-free fast path.
- Release verification retries cyna.dev until the new version is live, and the
  build tool derives installed LLVM paths from the pinned bundle version.
- `aarch64-none-elf` builds now use strict alignment, so LLVM cannot introduce
  unaligned multi-byte accesses in early bare-metal code.
- Assigning to a struct field now writes directly to that field instead of
  copying and rewriting the whole value. This keeps large state updates from
  overflowing small stacks.

## Upgrade notes

- No language syntax migration is required from 0.9.1.
- Implement `Hash` for custom `Map` keys and `Set` elements that currently
  implement only `Equal`.
- Move `std.config` code from `startup`, `runtime`, and `readonly` to a
  `Setting` schema loaded with `load()` or refreshed with `refresh()`.
- Replace `std.process.Env` usage with the process environment functions. Treat
  `CommandBuilder` as single-use, and borrow `args()` instead of owning it.
- Implement `Default` for nominal element types used with empty fixed arrays.
- Rebuild native programs and refresh package lockfiles with Cyna 0.9.2.

See [0.9.1 release notes](release-0.9.1.md) for the previous release.
