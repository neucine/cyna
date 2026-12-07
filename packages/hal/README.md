# Hardware packages

This directory holds chip and board support outside the standard library.
Organize packages by vendor, optionally by hardware family, then by `soc`,
`som`, `bsp`, or `driver`. Each package has
its own `cyna.toml` and can set its own release version and supported targets.

The shared interfaces and register access helpers live in `std.embedded`.
Hardware packages can import them, but a new chip or board does not need to be
added to `std`.

## Package layout

Keep each hardware package self-contained. Put its manifest, source files, and
hardware data together so another SoC or board can follow the same pattern:

```text
hal/
  vendor/family/
    soc/chip/
      cyna.toml
      src/device.cy
      svd/chip.svd
    som/module/
      cyna.toml
      src/module.cy
    bsp/board/
      cyna.toml
      src/uart.cy
```

Use `src = "src"` in each manifest. A SoC package defines registers, on-chip
peripherals, and chip-level setup. A system-on-module (SoM) package describes
memory, clocks, power setup, and devices fixed to a reusable module. A board
support package (BSP) supplies the final board's pin assignments, wiring,
carrier devices, and setup. Put each fact in the lowest layer where it holds
for every consumer. Drivers shared by several boards can have their own
package under `vendor/driver/`.

The dependency path is SoC → SoM → BSP when a reusable module sits on a
carrier board. The SoM depends on the SoC, and the BSP depends on the SoM.
For an MCU mounted directly on a board, skip the SoM package: the BSP depends
on the SoC. Do not create an empty SoM package just to fill the layout.

Declare the immediate hardware dependency in each package's `cyna.toml`.
Paths are relative to the package directory. For a board using a SoC directly:

```toml
name = "hal_vendor_board"
src = "src"

[dependencies]
hal_vendor_chip = { path = "../../soc/chip" }
```

The board's source can then import a chip module, such as
`import hal_vendor_chip.device;`. For a module-based board, replace that
dependency with the SoM package; its manifest depends on the SoC package.
Applications depend on the board package they use. The QEMU AArch64 virt BSP
is an exception: it has no separate SoC package to depend on.

The [SiFive FE310](sifive/soc/fe310/README.md) package supplies a generated
register map. The [QEMU AArch64 virt](qemu/bsp/aarch64_virt/README.md) package
is a seed board package with a UART driver and a runnable example.
The [STM32U575 SoC](st/stm32/soc/u575/README.md) and
[NUCLEO-U575ZI-Q BSP](st/stm32/bsp/nucleo_u575zi_q/README.md) provide a
buildable Cortex-M33 UART and GPIO example, plus SPI1 and I²C1 bus setup;
their SoC register references are generated from the chip SVD. Output on the
board remains to be checked.

The [XCK26 SoC](amd/kria/soc/xck26/README.md),
[Kria K26 SoM](amd/kria/som/k26/README.md), and
[KR260 BSP](amd/kria/bsp/kr260/README.md) include a compile-only
[bare-metal UART experiment](../../examples/kria_k26_uart/README.md).
KR260's normal application path is Linux; the experiment is kept separately.

Contributions should include the hardware revision, source of register
definitions, supported target, a buildable example, and how the result was
checked on a board or emulator.

When developing a package that an application has already installed, change
its version before rebuilding the application. Cyna prefers the installed copy
of a local dependency when its name and version match; the build refreshes the
application's dependency lock for the new version.
