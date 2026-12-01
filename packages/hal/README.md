# Hardware packages

This directory holds chip and board support outside the standard library.
Keep source files under `src/<vendor>/<soc|bsp|driver>/<name>/`. Put each
package's `cyna.toml` and README under `<vendor>/<soc|bsp|driver>/<name>/`.
The manifest sets `src = "../../../src"` and lists its files relative to that
shared source root. Each package can set its own version and supported targets.

The shared interfaces and register access helpers live in `std.embedded`.
Hardware packages can import them, but a new chip or board does not need to be
added to `std`.

The [SiFive FE310](sifive/soc/fe310/README.md) package supplies a generated
register map. The [QEMU AArch64 virt](qemu/bsp/aarch64_virt/README.md) package
is a seed board package with a UART driver and a runnable example.

Contributions should include the hardware revision, source of register
definitions, supported target, a buildable example, and how the result was
checked on a board or emulator.

When developing a package that an application has already installed, change
its version before rebuilding the application. Cyna prefers the installed copy
of a local dependency when its name and version match; the build refreshes the
application's dependency lock for the new version.
