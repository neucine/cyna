# Cyna SVD Generator

`svdgen` converts CMSIS-SVD files into Cyna SoC modules that use
`std.embedded.mmio`.

```sh
cd tools/svdgen
go run . -i path/to/chip.svd -o ../../packages/hal/vendor/soc/chip/src/device.cy -soc ChipName
```

For a large SVD, emit a named subset while keeping the complete SVD input:

```sh
go run . -i path/to/chip.svd -o path/to/device.cy \
  -peripherals GPIOA,GPIOB,RCC,USART1
```

Names match the SVD's peripheral names exactly. Unknown names cause an error.
The generator resolves `derivedFrom` entries before filtering, so a selected
peripheral can inherit a definition from one that is not emitted.

The generator emits a device module:

- device-level SVD metadata such as vendor and register width
- one struct per peripheral
- one fixed-address register constant for each register
- one nested packed struct per register, inside its peripheral
- `mmio.Reg32`, `mmio.Reg32RO`, `mmio.Reg32WO`, or fallback raw-width register types based on SVD access. When a register has no access setting, a shared access mode on all its fields takes precedence over the peripheral default. Mixed or unspecified field modes retain the peripheral default.
- `mmio.Reg32W1C` (or the matching width) when `modifiedWriteValues` is `oneToClear` on the register or on every field. SVDs without that metadata need an explicit device-specific view.
- reserved bit fields for gaps
- `enum` for ordinary field enumerations
- `flags` only when explicitly enabled and inferred from bitset-like values
- expanded register and cluster arrays
- common `derivedFrom` inheritance for peripherals, registers, clusters, fields,
  and enumerated values
- warnings for malformed SVD fields that overlap or exceed the register width

The generated file belongs to a vendor SoC package under `packages/hal`, with
its own manifest and public module path. Keep the SVD input alongside it and
add hand-written chip support in the same package when needed.
