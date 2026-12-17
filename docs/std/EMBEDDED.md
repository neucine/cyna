# std.embedded

`std.embedded` contains shared low-level tools and hardware contracts. Each
module lists its supported targets in `packages/std/cyna.toml`; importing a
module on another target is rejected during compilation.

| Module | Use |
| --- | --- |
| `std.embedded.arch` | Shared CPU state and architecture primitives. |
| `std.embedded.arch.barrier` | Compiler and memory fence operations. |
| `std.embedded.arch.cpu` | CPU wait and halt operations. |
| `std.embedded.mmio` | Typed volatile access to memory-mapped registers. |
| `std.embedded.hal` | Shared hardware error type. |
| `std.embedded.hal.gpio` | Portable pin contracts. |
| `std.embedded.hal.uart` | Portable byte-oriented UART contracts. |
| `std.embedded.hal.spi` | Full-duplex byte transfer; the caller controls chip select. |
| `std.embedded.hal.i2c` | Seven-bit write/read transactions with a repeated start. |

The first `arch` functions include placeholders for target-specific behavior;
check their implementations before relying on them for interrupt or power
control. `mmio` operations access a register at the supplied address, so the
address and layout must come from trusted chip documentation or a SoC package.
Its generic register wrappers keep read-only and write-only operations
separate. `update_raw_bits` and `clear_raw_bits` are for ordinary read/write
registers; the byte views are for registers whose manuals allow 8-bit access.

Concrete register maps, boards, and drivers live in [hardware
packages](https://github.com/neucine/cyna/tree/master/packages/hal). For example, the FE310 package
provides a generated register map, while the QEMU AArch64 virt board package
provides a PL011 UART implementation. Drivers can use `std.fmt` to prepare
text in caller storage and then send it through their own device API.
The STM32U575 SoC package has SVD-generated register references and provides
polling USART1 and GPIO implementations;
its NUCLEO-U575ZI-Q board package assigns the virtual COM port, user LEDs, and
B1 button. It also has a polling SPI1 master on Zio D13/D12/D11 with a
separate D10 chip-select pin. The [buildable board example](../../examples/nucleo_u575zi_q/README.md)
shows these contracts together. Hardware behavior has not been checked yet.
The board package also configures I²C1 on Zio D15/D14. Its caller supplies
timing for the attached bus and provides suitable pull-up resistors.
