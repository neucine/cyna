//! STM32U575 USART1 polling transmitter and receiver.

import { HalError } from std.embedded.hal;
import { ByteReadReady, UartRead, UartWrite } from std.embedded.hal.uart;
import std.embedded.mmio;
import .device;

const tx_ready: u32 = 1 << 7;
const transmit_complete: u32 = 1 << 6;
const transmitter_ack: u32 = 1 << 21;
const receiver_ack: u32 = 1 << 22;
const rx_ready: u32 = 1 << 5;
const overrun: u32 = 1 << 3;

pub struct Usart1 {}

// The caller enables the peripheral clock, configures its pins, and supplies
// the USART kernel clock frequency before using this device.
pub fn init(kernel_hz: u32, baud: u32): Usart1 ! HalError {
    if kernel_hz == 0 or baud == 0 {
        throw HalError.invalid_config;
    }
    const divisor = ((kernel_hz as u64) + (baud as u64) / 2) / (baud as u64);
    if divisor < 16 or divisor > 65535 {
        throw HalError.invalid_config;
    }

    device.usart1.cr1_disabled.write_raw(0);
    device.usart1.brr.write_raw(divisor as u32);
    // Default 8 data bits, one stop bit, no parity, oversampling by 16.
    device.usart1.cr1_disabled.write_raw((1 << 0) | (1 << 2) | (1 << 3));
    const status = device.usart1.isr_enabled;
    while (status.read_raw() & (transmitter_ack | receiver_ack)) !=
    (transmitter_ack | receiver_ack) {}
    return {};
}

impl Usart1: ByteReadReady {
    fn can_read(self: &Usart1): bool ! HalError {
        const status_bits = device.usart1.isr_enabled.read_raw();
        if (status_bits & overrun) != 0 {
            mmio.write_one_to_clear_view(device.usart1.icr).clear(overrun);
            throw HalError.overrun;
        }
        return (status_bits & rx_ready) != 0;
    }
}

impl Usart1: UartRead {
    fn read_byte(self: &Usart1): u8 ! HalError {
        while not self.can_read()! {}
        return device.usart1.rdr.read_raw() as u8;
    }
}

impl Usart1: UartWrite {
    fn write_byte(self: &Usart1, byte: u8): void ! HalError {
        const status = device.usart1.isr_enabled;
        while (status.read_raw() & tx_ready) == 0 {}
        device.usart1.tdr.write_raw(byte as u32);
        return;
    }

    fn flush(self: &Usart1): void ! HalError {
        const status = device.usart1.isr_enabled;
        while (status.read_raw() & transmit_complete) == 0 {}
        return;
    }
}
