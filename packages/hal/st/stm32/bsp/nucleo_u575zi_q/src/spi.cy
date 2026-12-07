//! SPI1 on Zio D13/D12/D11: PA5 SCK, PA6 MISO, PA7 MOSI.

import { HalError } from std.embedded.hal;
import { PinState } from std.embedded.hal.gpio;
import hal_st_stm32_u575.device;
import hal_st_stm32_u575.gpio;
import { Output } from hal_st_stm32_u575.gpio;
import hal_st_stm32_u575.spi1;
import { Spi1 } from hal_st_stm32_u575.spi1;

pub fn zio_spi1(): Spi1 ! HalError {
    const ahb2 = device.rcc.rcc_ahb2enr1;
    ahb2.set_raw_bits(1);
    const apb2 = device.rcc.rcc_apb2enr;
    apb2.set_raw_bits(1 << 12);
    if (apb2.read_raw() & (1 << 12)) == 0 {
        throw HalError.busy;
    }

    const mode = device.gpioa.gpio_moder;
    const mode_mask: u32 = (3 << 10) | (3 << 12) | (3 << 14);
    mode.update_raw_bits(mode_mask, (2 << 10) | (2 << 12) | (2 << 14));
    const afr_low = device.gpioa.gpio_afrl;
    const af_mask: u32 = (15 << 20) | (15 << 24) | (15 << 28);
    afr_low.update_raw_bits(af_mask, (5 << 20) | (5 << 24) | (5 << 28));

    // Reset MSIS/PCLK2 is 4 MHz, so this yields a 250 kHz SPI clock.
    // The caller owns a separate chip-select GPIO for its chosen device.
    return spi1.init(16);
}

// D10 is a software-controlled chip select for a device on the Zio header.
// It starts high so selecting the device requires an explicit set_low call.
pub fn zio_d10_chip_select(): Output ! HalError {
    return gpio.output_with_initial(gpio.Port.d, 14, PinState.high);
}
