import hal_qemu_aarch64_virt.uart;

export c("cyna_entry") fn cyna_entry(): void {
    uart.write_bytes("Cyna QEMU AArch64: ".bytes());
    uart.print_u64(42) catch (code) {
        uart.write_bytes("format failed".bytes());
    };
    uart.write_bytes("\n".bytes());
}

fn main(): i32 {
    return 0;
}
