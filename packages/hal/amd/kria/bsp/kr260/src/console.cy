//! KR260 USB/JTAG connector console under the AMD reference firmware setup.

import hal_amd_xck26.uartps;

pub const tx_mio: u8 = 36;
pub const rx_mio: u8 = 37;

// Uses UART1 routed to the carrier's J4 USB-UART interface. Firmware must
// configure the pins, clock, and baud rate before this is used.
pub fn configured(): uartps.UartPs {
    return uartps.uart1_configured();
}
