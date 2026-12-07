//! Polling access to a firmware-configured XCK26 PS UART.

import { HalError } from std.embedded.hal;
import { ByteReadReady, UartRead, UartWrite } from std.embedded.hal.uart;
import .device;

const tx_full: u32 = 1 << 4;
const tx_empty: u32 = 1 << 3;
const rx_empty: u32 = 1 << 1;
const tx_active: u32 = 1 << 11;

pub struct UartPs {
    pub registers: device.UartRegisters;
}

// Clock, pin routing, baud rate, and UART enable are supplied before use.
pub fn uart0_configured(): UartPs {
    return {
        registers: device.uart0()
    };
}

pub fn uart1_configured(): UartPs {
    return {
        registers: device.uart1()
    };
}

impl UartPs: ByteReadReady {
    fn can_read(self: &UartPs): bool ! HalError {
        return (self.registers.status().read_raw() & rx_empty) == 0;
    }
}

impl UartPs: UartRead {
    fn read_byte(self: &UartPs): u8 ! HalError {
        while not self.can_read()! {}
        return self.registers.rx_fifo().read_raw() as u8;
    }
}

impl UartPs: UartWrite {
    fn write_byte(self: &UartPs, byte: u8): void ! HalError {
        while (self.registers.status().read_raw() & tx_full) != 0 {}
        self.registers.tx_fifo().write_raw(byte as u32);
        return;
    }

    fn flush(self: &UartPs): void ! HalError {
        while (self.registers.status().read_raw() & (tx_empty | tx_active)) != tx_empty {}
        return;
    }
}
