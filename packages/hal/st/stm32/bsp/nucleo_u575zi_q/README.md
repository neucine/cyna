# NUCLEO-U575ZI-Q board support

This package sets up the board's default STLINK-V3E virtual COM port through
USART1 on PA9/PA10 and exposes the green, blue, and red user LEDs on PC7,
PB7, and PG2. It depends on the STM32U575 SoC package for UART and GPIO
access. The B1 user button uses PC13 and reads high while pressed. The pin
routing and default solder bridges are documented in
[ST UM2861](https://www.st.com/resource/en/user_manual/um2861-stm32u575ziq-nucleo-64-board-mb1549-stmicroelectronics.pdf).

`spi.zio_spi1()` sets up SPI1 master mode 0 at 250 kHz on Zio D13/D12/D11
(PA5/PA6/PA7). `spi.zio_d10_chip_select()` returns PD14 as an output that
starts high. The caller selects its attached device by driving that pin low
for the whole transfer, then high again. The board package does not assume
which SPI device is connected.

`i2c.zio_i2c1(timing)` configures I²C1 on Zio D15/D14 (PB8/PB9) as
open-drain pins. Provide pull-up resistors suited to the connected bus and a
`TIMINGR` value calculated for its rise/fall times, desired speed, and I²C1
kernel clock. The package does not guess a timing value from the MCU clock.

The `board/` directory provides a default linker script and Cortex-M startup
file for a flash image using the board's STM32U575. Applications select these
paths in their own build manifest and may supply a different memory layout.

Build the [UART example](../../../../../../examples/nucleo_u575zi_q/README.md)
to produce an ELF or binary image. Hardware output has not yet been verified.
