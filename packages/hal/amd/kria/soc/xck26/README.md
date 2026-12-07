# XCK26 SoC: bare-metal experiment

This package has a small PS UART register subset and polling driver for
freestanding Cortex-A53 experiments. The `device` module owns UART0 and UART1
addresses; `uartps` implements the shared UART contracts. The driver assumes
earlier firmware has enabled the clock, routed pins, and set baud and frame
format. This package does not provide startup or a boot image.

The UART addresses and offsets follow AMD's
[Zynq UltraScale+ register reference](https://docs.amd.com/r/en-US/ug1087-zynq-ultrascale-registers/UART-Module).
This small subset is hand-checked. A vendor CMSIS-SVD for K26 was not
available in this work, so `svdgen` was not used.

The normal KR260 application path is Linux. A Linux Cyna application should
use the kernel's serial device on Cyna's hosted AArch64 Linux target. This
package is kept for separate bare-metal work.
