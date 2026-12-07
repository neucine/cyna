//! Byte-oriented, full-duplex SPI bus contract.

import std.embedded.hal;

pub protocol SpiTransfer {
    // Send and receive one byte per position. The slices must have equal length.
    // The caller controls chip select around the entire transfer.
    fn transfer(self: &Self, tx: []const u8, rx: []u8): void ! hal.HalError;
}
