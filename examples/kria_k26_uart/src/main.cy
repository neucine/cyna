//! Bare-metal object example; firmware must configure UART1 before main.

import hal_amd_kr260.console;

fn main(): i32 {
    var uart = console.configured();
    uart.write_byte(75) catch (error) {
        return 1;
    };
    uart.flush() catch (error) {
        return 2;
    };
    return console.tx_mio as i32;
}
