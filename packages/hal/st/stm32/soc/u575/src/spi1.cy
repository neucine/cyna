//! STM32U575 SPI1 polling master, mode 0, eight-bit data.

import std.embedded.mmio;
import { HalError } from std.embedded.hal;
import { SpiTransfer } from std.embedded.hal.spi;
import .device;

const rx_ready: u32 = 1 << 0;
const tx_ready: u32 = 1 << 1;
const end_of_transfer: u32 = 1 << 3;
const overrun: u32 = 1 << 6;
const mode_fault: u32 = 1 << 9;
const internal_nss_high: u32 = 1 << 12;

pub struct Spi1 {}

// The caller enables SPI1's clock and assigns SCK, MISO, and MOSI pins.
// divider is a power of two from 2 through 256.
pub fn init(divider: u32): Spi1 ! HalError {
    if divider < 2 or divider > 256 {
        throw HalError.invalid_config;
    }
    var value: u32 = 2;
    var prescaler: u32 = 0;
    while value < divider {
        value = value * 2;
        prescaler = prescaler + 1;
    }
    if value != divider {
        throw HalError.invalid_config;
    }

    device.spi1.spi_cr1.write_raw(internal_nss_high);
    // Eight-bit frames and CRC size. The CRC size also avoids ES0499's
    // last-received-byte issue when CRC is disabled and TSIZE is nonzero.
    device.spi1.spi_cfg1.write_raw(7 | (7 << 16) | (prescaler << 28));
    // Master, software chip select, full duplex, CPOL=0, CPHA=0.
    device.spi1.spi_cfg2.write_raw((1 << 22) | (1 << 26));
    return {};
}

fn wait_for(mask: u32): void ! HalError {
    while true {
        const status = device.spi1.spi_sr.read_raw();
        if (status & (overrun | mode_fault)) != 0 {
            device.spi1.spi_ifcr.write_raw(overrun | mode_fault);
            device.spi1.spi_cr1.write_raw(internal_nss_high);
            throw HalError.bus;
        }
        if (status & mask) != 0 {
            return;
        }
    }
}

impl Spi1: SpiTransfer {
    fn transfer(self: &Spi1, tx: []const u8, rx: []u8): void ! HalError {
        if tx.len() != rx.len() or tx.len() > 65535 {
            throw HalError.invalid_config;
        }
        if tx.len() == 0 {
            return;
        }

        device.spi1.spi_ifcr.write_raw(end_of_transfer);
        device.spi1.spi_cr2.write_raw(tx.len() as u32);
        device.spi1.spi_cr1.write_raw(internal_nss_high | 1);
        device.spi1.spi_cr1.set_raw_bits(1 << 9);
        var index: usize = 0;
        while index < tx.len() {
            wait_for(tx_ready)!;
            mmio.byte_write_view(device.spi1.spi_txdr).write_raw(tx[index]);
            wait_for(rx_ready)!;
            rx[index] = mmio.byte_read_view(device.spi1.spi_rxdr).read_raw();
            index = index + 1;
        }
        wait_for(end_of_transfer)!;
        device.spi1.spi_ifcr.write_raw(end_of_transfer);
        device.spi1.spi_cr1.write_raw(internal_nss_high);
        return;
    }
}
