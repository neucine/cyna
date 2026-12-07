//! I²C1 on Zio D15/D14: PB8 SCL and PB9 SDA.

import { HalError } from std.embedded.hal;
import hal_st_stm32_u575.device;
import hal_st_stm32_u575.i2c1;
import { I2c1 } from hal_st_stm32_u575.i2c1;

// timing is the STM32 TIMINGR value for this bus's pull-ups, capacitance,
// desired speed, and the selected I²C1 kernel clock.
pub fn zio_i2c1(timing: u32): I2c1 ! HalError {
    const ahb2 = device.rcc.rcc_ahb2enr1;
    ahb2.set_raw_bits(1 << 1);
    const apb1 = device.rcc.rcc_apb1enr1;
    apb1.set_raw_bits(1 << 21);
    if (apb1.read_raw() & (1 << 21)) == 0 {
        throw HalError.busy;
    }

    const open_drain = device.gpiob.gpio_otyper;
    open_drain.set_raw_bits((1 << 8) | (1 << 9));
    const afr_high = device.gpiob.gpio_afrh;
    afr_high.update_raw_bits((15 << 0) | (15 << 4), (4 << 0) | (4 << 4));
    const mode = device.gpiob.gpio_moder;
    mode.update_raw_bits((3 << 16) | (3 << 18), (2 << 16) | (2 << 18));
    return i2c1.init(timing);
}
