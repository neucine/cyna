# SiFive FE310 register map

This package provides the generated FE310 register definitions for
`riscv32-none-elf`. It uses `std.embedded.mmio` for typed volatile registers.

The source SVD is in `svd/fe310.svd`. To regenerate the module from the
repository root:

```sh
cd tools/svdgen
go run . -i ../../packages/hal/sifive/soc/fe310/svd/fe310.svd \
  -o ../../packages/hal/src/sifive/soc/fe310/device.cy -soc FE310
```

In a project manifest, add a local dependency on this package:

```toml
[dependencies]
hal_sifive_fe310 = { path = "path/to/cyna/packages/hal/sifive/soc/fe310" }
```

Then import `hal_sifive_fe310.device`. This is a register map, not a complete
board support package; startup, clock setup, pin selection, and drivers still
depend on the chosen board.
