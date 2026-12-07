const std = @import("std");
const helpers = @import("../helpers.zig");

test "mmio register wrapper supports typed and raw volatile access" {
    const source =
        \\import std.embedded.mmio;
        \\
        \\packed struct Status {
        \\    ready: u1;
        \\    mode: u3;
        \\    error: u4;
        \\}
        \\packed struct DataRegister {
        \\    byte: u8;
        \\    reserved: u24;
        \\}
        \\
        \\fn main(): i32 {
        \\    var status = new Status { ready: 0, mode: 0, error: 0 };
        \\    const ptr: *Status = status.ptr();
        \\    unchecked {
        \\        const raw = ptr as~ usize;
        \\        const reg = mmio.reg<Status, u8>(raw);
        \\        reg.write(Status { ready: 1, mode: 2, error: 3 });
        \\        if reg.read().mode != 2 {
        \\            return 1;
        \\        }
        \\        reg.write_raw(53 as u8);
        \\        if reg.read_raw() != (53 as u8) {
        \\            return 2;
        \\        }
        \\        if reg.read().mode != 2 {
        \\            return 3;
        \\        }
        \\        reg.modify_raw(0xf1 as u8, 0x0c as u8);
        \\        if reg.read().mode != 6 {
        \\            return 4;
        \\        }
        \\        const desired: u3 = 5;
        \\        reg.modify(|value| {
        \\            value.mode = desired;
        \\        });
        \\        if reg.read().mode != 5 {
        \\            return 5;
        \\        }
        \\        reg.write_raw(0xf0 as u8);
        \\        reg.update_raw_bits(0x30 as u8, 0x0c as u8);
        \\        if reg.read_raw() != (0xcc as u8) {
        \\            return 6;
        \\        }
        \\        reg.clear_raw_bits(0x0c as u8);
        \\        if reg.read_raw() != (0xc0 as u8) {
        \\            return 7;
        \\        }
        \\    }
        \\    var data = new DataRegister { byte: 0, reserved: 0 };
        \\    const data_ptr: *DataRegister = data.ptr();
        \\    unchecked {
        \\        const address = data_ptr as~ usize;
        \\        const data_write = mmio.reg32_wo<DataRegister>(address);
        \\        const data_read = mmio.reg32_ro<DataRegister>(address);
        \\        mmio.byte_write_view(data_write).write_raw(0x5a as u8);
        \\        if mmio.byte_read_view(data_read).read_raw() != (0x5a as u8) {
        \\            return 8;
        \\        }
        \\        const clear_register = mmio.write_one_to_clear_view(data_write);
        \\        clear_register.clear(0x04 as u32);
        \\        if data_read.read_raw() != (0x04 as u32) {
        \\            return 9;
        \\        }
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "mmio_register_typed_raw_access", "native_mmio_register_typed_raw_access.cy", source, 42);
}
