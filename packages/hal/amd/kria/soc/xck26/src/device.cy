//! XCK26 processing-system UART register addresses for bare-metal work.

import std.embedded.mmio;

pub const uart0_base: usize = 0xff000000;
pub const uart1_base: usize = 0xff010000;

pub struct UartRegisters {
    pub base: usize;

    pub fn status(self: UartRegisters): mmio.Reg32RO<u32> {
        return mmio.reg32_ro<u32>(self.base + 0x2c);
    }

    pub fn rx_fifo(self: UartRegisters): mmio.Reg32RO<u32> {
        return mmio.reg32_ro<u32>(self.base + 0x30);
    }

    pub fn tx_fifo(self: UartRegisters): mmio.Reg32WO<u32> {
        return mmio.reg32_wo<u32>(self.base + 0x30);
    }
}

pub fn uart0(): UartRegisters {
    return {
        base: uart0_base
    };
}

pub fn uart1(): UartRegisters {
    return {
        base: uart1_base
    };
}
