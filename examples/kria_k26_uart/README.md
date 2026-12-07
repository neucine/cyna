# KR260 bare-metal UART experiment

This example checks the XCK26 SoC, K26 SoM, and KR260 BSP together. It builds
an AArch64 object file, not a boot image. If called after firmware has set up
UART1, it writes one byte through the KR260 J4 USB UART console.

From the repository root:

```sh
cyna check examples/kria_k26_uart
cyna build examples/kria_k26_uart
```

The object is under `examples/kria_k26_uart/build/`. Running it needs a
separate startup and boot experiment. The normal KR260 application path is
Linux and should use the kernel serial device; this object is not a Linux
application.
