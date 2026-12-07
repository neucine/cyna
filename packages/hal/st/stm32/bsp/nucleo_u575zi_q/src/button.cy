//! Default B1 user button on PC13; high while pressed.

import { HalError } from std.embedded.hal;
import hal_st_stm32_u575.gpio;
import { Input } from hal_st_stm32_u575.gpio;

pub fn user(): Input ! HalError {
    return gpio.input(gpio.Port.c, 13);
}
