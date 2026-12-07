# STM32U575 SoC

This package provides an STM32U575 USART1 polling transmitter and receiver,
GPIO pin access, a polling SPI1 master, and a polling I²C1 controller. It uses
`std.embedded.mmio` for registers and implements the shared UART, GPIO, SPI,
and I²C contracts. Peripheral
clocks and pin assignments belong to a board or module package. The drivers
use register references from the generated `device` module. Bit masks remain
in the driver where they describe a specific operation.

The input [STM32U575 SVD](svd/STM32U575.svd) is ST's Apache-2.0 device file,
obtained from the [modm STM32 SVD mirror](https://github.com/modm-io/cmsis-svd-stm32/blob/1761a45d754ac51a1156e17f75932c40dd95e645/stm32u5/STM32U575.svd).
Its SHA-256 is
`375361b4fdca7f55987e187480e7ba2061dfcbea6baedb32e543b8c662ddb5d8`.
To regenerate the currently used peripherals from the repository root:

```sh
cd tools/svdgen
go run . -i ../../packages/hal/st/stm32/soc/u575/svd/STM32U575.svd \
  -o ../../packages/hal/st/stm32/soc/u575/src/device.cy \
  -peripherals GPIOA,GPIOB,GPIOC,GPIOD,GPIOE,GPIOF,GPIOG,GPIOH,RCC,USART1,SPI1,I2C1
```

Keep the full SVD as input and add another name to the filter as the SoC
package gains peripherals. The source file is generated; do not edit it by
hand. The SVD generator accepts upper-case `0X` addresses used by this file.
SPI1 sets its CRC size to eight bits even with CRC disabled, following the
[STM32U575 errata](https://www.st.com/resource/en/errata_sheet/es0499-stm32u575xx-and-stm32u585xx-device-errata-stmicroelectronics.pdf).
I²C1 supports 7-bit addresses and at most 255 bytes in each direction per
transaction. It returns `no_ack`, `arbitration_lost`, `bus`, or `timeout` when
polling detects a failure. Its timeout is a bounded poll count, not a time
measurement.

The [NUCLEO-U575ZI-Q example](../../../../../../examples/nucleo_u575zi_q/README.md)
shows a board configuration and build. Hardware output has not yet been
verified.
