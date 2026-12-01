# Hardware packages

This directory holds chip and board support outside the standard library.
Organize packages by vendor, then by `soc`, `bsp`, or `driver`. Each package has
its own `cyna.toml` and can set its own release version and supported targets.

The shared interfaces and register access helpers live in `std.embedded`.
Hardware packages can import them, but a new chip or board does not need to be
added to `std`.

## Package layout

Keep each hardware package self-contained. Put its manifest, source files, and
hardware data together so another SoC or board can follow the same pattern:

```text
hal/
  vendor/
    soc/chip/
      cyna.toml
      src/device.cy
      svd/chip.svd
    bsp/board/
      cyna.toml
      src/uart.cy
```

Use `src = "src"` in each manifest. A SoC package defines chip peripherals;
a board support package (BSP) adds board-specific pin assignments, clocks,
and connected devices. Drivers shared by several boards can have their own
package under `vendor/driver/`.

When a board uses a SoC package, declare that dependency in the board's
`cyna.toml`. Paths are relative to the board package directory:

```toml
name = "hal_vendor_board"
src = "src"

[dependencies]
hal_vendor_chip = { path = "../../soc/chip" }
```

The board's source can then import a chip module, such as
`import hal_vendor_chip.device;`. Applications depend on the board package
they use. The QEMU AArch64 virt BSP is an exception: it has no separate SoC
package to depend on.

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
