//! STM32U575 I²C1 polling controller for seven-bit addresses.

import { HalError } from std.embedded.hal;
import { I2cBus } from std.embedded.hal.i2c;
import std.embedded.mmio;
import .device;

const tx_ready: u32 = 1 << 1;
const rx_ready: u32 = 1 << 2;
const nack: u32 = 1 << 4;
const stop: u32 = 1 << 5;
const transfer_complete: u32 = 1 << 6;
const bus_error: u32 = 1 << 8;
const arbitration_lost: u32 = 1 << 9;
const busy: u32 = 1 << 15;
const clear_events: u32 = nack | stop | bus_error | arbitration_lost;

pub struct I2c1 {}

// The caller enables I²C1's clock, configures open-drain pins and pull-ups,
// and supplies a TIMINGR value for the selected kernel clock and bus wiring.
pub fn init(timing: u32): I2c1 ! HalError {
    if timing == 0 {
        throw HalError.invalid_config;
    }
    device.i2c1.cr1.write_raw(0);
    device.i2c1.timingr.write_raw(timing);
    mmio.write_one_to_clear_view(device.i2c1.icr).clear(clear_events);
    device.i2c1.cr1.write_raw(1);
    return {};
}

fn reset_after_error(): void {
    device.i2c1.cr1.write_raw(0);
    mmio.write_one_to_clear_view(device.i2c1.icr).clear(clear_events);
    device.i2c1.cr1.write_raw(1);
}

fn wait_for(mask: u32): void ! HalError {
    var attempts: u32 = 0;
    while attempts < 1000000 {
        const status = device.i2c1.isr.read_raw();
        if (status & nack) != 0 {
            reset_after_error();
            throw HalError.no_ack;
        }
        if (status & arbitration_lost) != 0 {
            reset_after_error();
            throw HalError.arbitration_lost;
        }
        if (status & bus_error) != 0 {
            reset_after_error();
            throw HalError.bus;
        }
        if (status & mask) != 0 {
            return;
        }
        attempts = attempts + 1;
    }
    reset_after_error();
    throw HalError.timeout;
}

impl I2c1: I2cBus {
    fn write_read(self: &I2c1, address: u8, write: []const u8, read: []u8): void ! HalError {
        if address >= 128 or write.len() > 255 or read.len() > 255 or
        (write.len() == 0 and read.len() == 0) {
            throw HalError.invalid_config;
        }
        if (device.i2c1.isr.read_raw() & busy) != 0 {
            throw HalError.busy;
        }

        const shifted_address = (address as u32) << 1;
        if write.len() != 0 {
            var autoend: u32 = 0;
            if read.len() == 0 {
                autoend = 1 << 25;
            }
            device.i2c1.cr2.write_raw(shifted_address |
                ((write.len() as u32) << 16) | autoend | (1 << 13)
            );
            var index: usize = 0;
            while index < write.len() {
                wait_for(tx_ready)!;
                device.i2c1.txdr.write_raw(write[index] as u32);
                index = index + 1;
            }
            if read.len() != 0 {
                wait_for(transfer_complete)!;
            }
        }

        if read.len() != 0 {
            device.i2c1.cr2.write_raw(shifted_address |
                (1 << 10) | ((read.len() as u32) << 16) | (1 << 25) | (1 << 13)
            );
            var index: usize = 0;
            while index < read.len() {
                wait_for(rx_ready)!;
                read[index] = device.i2c1.rxdr.read_raw() as u8;
                index = index + 1;
            }
        }
        wait_for(stop)!;
        mmio.write_one_to_clear_view(device.i2c1.icr).clear(stop);
        return;
    }
}
