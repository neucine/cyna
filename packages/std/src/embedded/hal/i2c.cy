//! Seven-bit I²C controller transaction contract.

import std.embedded.hal;

pub protocol I2cBus {
    // Write bytes, then read bytes using a repeated START when both are nonempty.
    // An empty read or write slice gives a one-direction transaction.
    fn write_read(self: &Self, address: u8, write: []const u8, read: []u8): void ! hal.HalError;
}
