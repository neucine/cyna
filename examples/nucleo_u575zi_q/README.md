# STM32U575 UART and LED bring-up

This example builds a Cortex-M33 image for the NUCLEO-U575ZI-Q. The SoC
package owns USART1 register access. The board package enables its clock and
sets PA9/PA10 to alternate function 7 for the default STLINK-V3E virtual COM
port. The BSP also assigns the board's user LEDs to PC7, PB7, and PG2. The
application turns on the green LED, checks the B1 button once and turns on
the blue LED if it is pressed, sends `Cyna STM32U575` followed by a line
ending, then echoes one received byte if one is already waiting.

Build from the Cyna repository root:

```sh
zig-out/bin/cyna build examples/nucleo_u575zi_q
```

The ELF and binary are written under `examples/nucleo_u575zi_q/build/`.
Program the ELF at the board's flash base, then open the ST-LINK virtual COM
port at 115200 baud, 8 data bits, no parity, and one stop bit. Use the
ST-LINK USB connector for the virtual COM port. The example assumes the
board's default USART1 VCP solder-bridge setting and reset clock setup.

The BSP supplies the default [linker script](../../packages/hal/st/stm32/bsp/nucleo_u575zi_q/board/link.ld)
and [startup file](../../packages/hal/st/stm32/bsp/nucleo_u575zi_q/board/start.S).
The application selects them in its manifest and can choose different files
for another memory layout. The startup file supplies a Cortex-M vector table,
initializes `.data` and `.bss`, and calls Cyna. This image has been checked by building and inspecting
its vector table; LED and UART behavior have not been run on the board. The example
lists both the BSP and SoC as dependencies because the current Cyna package
loader does not resolve the BSP's transitive SoC dependency during imports.

Hardware references: [ST board user manual UM2861](https://www.st.com/resource/en/user_manual/um2861-stm32u575ziq-nucleo-64-board-mb1549-stmicroelectronics.pdf),
[STM32U5 reference manual RM0456](https://www.st.com/resource/en/reference_manual/rm0456-stm32u5-series-armbased-32bit-mcus-stmicroelectronics.pdf),
and the [STM32U575 device header](https://github.com/STMicroelectronics/cmsis_device_u5/blob/master/Include/stm32u575xx.h).
