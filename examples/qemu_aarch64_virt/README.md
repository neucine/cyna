# QEMU AArch64 virt

This example boots a Cyna program on QEMU's AArch64 `virt` machine and prints
through its PL011 UART. It uses the board package in `packages/hal` and formats
the number `42` into a fixed stack buffer. It does not install an allocator.

From the repository root:

```sh
zig build
zig-out/bin/cyna build examples/qemu_aarch64_virt
qemu-system-aarch64 -machine virt -cpu cortex-a53 -nographic \
  -kernel examples/qemu_aarch64_virt/build/qemu-aarch64-virt.elf
```

Expected serial output: `Cyna QEMU AArch64: 42`. Stop QEMU with `Ctrl-A`, then
`X`.

For an automated build and boot check, run:

```sh
python3 examples/qemu_aarch64_virt/verify.py
```
