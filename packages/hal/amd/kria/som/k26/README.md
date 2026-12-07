# Kria K26 system-on-module

This package records hardware facts fixed to the K26 module: SD0 is wired to
on-module eMMC, one PS SPI port is reserved for its TPM, and the MIO banks use
the module's 1.8 V supply. It depends on the XCK26 SoC package.

UART pin routing and the external serial connection depend on the carrier
and boot firmware. Linux applications can use these hardware facts on Cyna's
hosted AArch64 Linux target.

Source: AMD's [K26 data sheet](https://docs.amd.com/r/en-US/ds987-k26-som).
