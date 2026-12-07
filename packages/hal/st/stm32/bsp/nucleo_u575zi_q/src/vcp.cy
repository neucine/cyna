//! Default STLINK-V3E virtual COM port on USART1 PA9/PA10.

import { HalError } from std.embedded.hal;
import hal_st_stm32_u575.device;
import hal_st_stm32_u575.usart1;
import { Usart1 } from hal_st_stm32_u575.usart1;

pub fn init(): Usart1 ! HalError {
    // The reset clock is 4 MHz MSIS. Keep the default USART1 kernel clock.
    const ahb2 = device.rcc.rcc_ahb2enr1;
    ahb2.set_raw_bits(1);
    const apb2 = device.rcc.rcc_apb2enr;
    apb2.set_raw_bits(1 << 14);
    if (apb2.read_raw() & (1 << 14)) == 0 {
        throw HalError.busy;
    }

    // PA9 and PA10: alternate function 7, USART1 TX and RX.
    const mode = device.gpioa.gpio_moder;
    mode.update_raw_bits((3 << 18) | (3 << 20), (2 << 18) | (2 << 20));
    const afr_high = device.gpioa.gpio_afrh;
    afr_high.update_raw_bits((15 << 4) | (15 << 8), (7 << 4) | (7 << 8));
    return usart1.init(4000000, 115200);
}
