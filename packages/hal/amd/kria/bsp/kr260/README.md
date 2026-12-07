# KR260 board support: bare-metal experiment

This package selects UART1 as the KR260 console under AMD's reference
firmware setup. The carrier routes MIO36 (TX) and MIO37 (RX) to its J4 USB
UART and JTAG connector. `console.configured()` returns the SoC driver; it
does not change clocks, pins, or baud.

This is a freestanding experiment, separate from KR260's normal Linux
application path. The [object example](../../../../../../examples/kria_k26_uart/README.md)
checks compilation but is not a bootable image.

Sources: AMD's [KR260 user guide](https://docs.amd.com/r/en-US/ug1092-kr260-starter-kit/Interfaces)
and [Kria carrier guide](https://docs.amd.com/r/en-US/ug1091-carrier-card-design/SOM-MIO-Design-Considerations).
