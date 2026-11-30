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

The first `arch` functions include placeholders for target-specific behavior;
check their implementations before relying on them for interrupt or power
control. `mmio` operations access a register at the supplied address, so the
address and layout must come from trusted chip documentation or a SoC package.

Concrete register maps, boards, and drivers live in [hardware
packages](https://github.com/neucine/cyna/tree/main/packages/hal). For example, the FE310 package
provides a generated register map, while the QEMU AArch64 virt board package
provides a PL011 UART implementation. Drivers can use `std.fmt` to prepare
text in caller storage and then send it through their own device API.
