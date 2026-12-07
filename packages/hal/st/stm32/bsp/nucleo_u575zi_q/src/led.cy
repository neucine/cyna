//! User LEDs on the NUCLEO-U575ZI-Q default board wiring.

import { HalError } from std.embedded.hal;
import hal_st_stm32_u575.gpio;
import { Output } from hal_st_stm32_u575.gpio;

pub fn green(): Output ! HalError {
    return gpio.output(gpio.Port.c, 7);
}

pub fn blue(): Output ! HalError {
    return gpio.output(gpio.Port.b, 7);
}

pub fn red(): Output ! HalError {
    return gpio.output(gpio.Port.g, 2);
}
