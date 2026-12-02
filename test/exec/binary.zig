const std = @import("std");
const helpers = @import("../helpers.zig");

test "fixed-width binary conversion follows explicit byte order" {
    const source =
        \\import std.binary;
        \\fn main(): i32 {
        \\    const bytes16: [2]u8 = [0xca, 0xfe];
        \\    if binary.u16_from_be(bytes16) != 0xcafe { return 1; }
        \\    if binary.u16_from_le(bytes16) != 0xfeca { return 2; }
        \\    const be16 = binary.u16_to_be(0xcafe);
        \\    const le16 = binary.u16_to_le(0xcafe);
        \\    if be16[0] != 0xca or be16[1] != 0xfe { return 3; }
        \\    if le16[0] != 0xfe or le16[1] != 0xca { return 4; }
        \\    const bytes32: [4]u8 = [0xca, 0xfe, 0xba, 0xbe];
        \\    const expected: u32 = 0xcafebabe;
        \\    if binary.u32_from_be(bytes32) != expected { return 5; }
        \\    const reverse: [4]u8 = [0xbe, 0xba, 0xfe, 0xca];
        \\    if binary.u32_from_le(reverse) != expected { return 6; }
        \\    const be32 = binary.u32_to_be(expected);
        \\    const le32 = binary.u32_to_le(expected);
        \\    if be32[0] != 0xca or be32[3] != 0xbe { return 7; }
        \\    if le32[0] != 0xbe or le32[3] != 0xca { return 8; }
        \\    const zero16: [2]u8 = [0, 0];
        \\    if binary.u16_from_be(zero16) != 0 { return 9; }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "binary_fixed_width.cy", source, 0);
}
