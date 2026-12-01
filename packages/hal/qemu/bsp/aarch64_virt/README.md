# QEMU AArch64 virt board

This seed board package supports the PL011 UART on QEMU's AArch64 `virt`
machine. `uart0()` returns a device that implements
`std.embedded.hal.uart.UartWrite`. The package imports `std.embedded.mmio` for
register access and uses `std.fmt` for a heap-free decimal print helper. The
UART address and register behavior are specific to this QEMU board package;
portable drivers do not import it.

See the [runnable example](../../../../../examples/qemu_aarch64_virt/README.md)
for the linker script, startup code, build command, and QEMU command.
