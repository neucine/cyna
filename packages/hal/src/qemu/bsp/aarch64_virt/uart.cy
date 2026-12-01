import std.embedded.mmio;
import std.fmt;
import { HalError } from std.embedded.hal;
import { UartWrite } from std.embedded.hal.uart;

const data_addr: usize = 0x09000000;
const tx_fifo_full: u32 = 1 << 5;
const busy: u32 = 1 << 3;

pub struct Pl011 {
    pub base: usize;
}

pub fn uart0(): Pl011 {
    return {
        base: data_addr
    };
}

impl Pl011: UartWrite {
    fn write_byte(self: &Pl011, byte: u8): void ! HalError {
        write_at(self.base, byte);
        return;
    }

    fn flush(self: &Pl011): void ! HalError {
        const status = mmio.reg32_ro<u32>(self.base + 0x18);
        while (status.read_raw() & busy) != 0 {}
        return;
    }
}

fn write_at(base: usize, byte: u8): void {
    const status = mmio.reg32_ro<u32>(base + 0x18);
    const data = mmio.reg32_wo<u32>(base);
    while (status.read_raw() & tx_fifo_full) != 0 {}
    data.write_raw(byte as u32);
}

pub fn write_byte(byte: u8): void {
    write_at(data_addr, byte);
}

pub fn write_bytes(bytes: []const u8): void {
    var index: usize = 0;
    while index < bytes.len() {
        write_byte(bytes[index]);
        index = index + 1;
    }
}

pub fn print_u64(value: u64): void ! fmt.FormatError {
    var scratch: [20]u8 = [];
    const count = try fmt.u64_into(scratch[..], value);
    write_bytes(scratch[..count]);
    return;
}
