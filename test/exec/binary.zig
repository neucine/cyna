const std = @import("std");
const helpers = @import("../helpers.zig");

test "binary conversion accepts slices and follows explicit byte order" {
    const source =
        \\import std.binary;
        \\import { BinaryError } from std.binary;
        \\fn main(): i32 {
        \\    const bytes16: [4]u8 = [0x00, 0xca, 0xfe, 0x00];
        \\    if binary.u16_from_be(bytes16[1..3]) != 0xcafe { return 1; }
        \\    if binary.u16_from_le(bytes16[1..3]) != 0xfeca { return 2; }
        \\    const be16 = binary.u16_to_be(0xcafe);
        \\    const le16 = binary.u16_to_le(0xcafe);
        \\    if be16[0] != 0xca or be16[1] != 0xfe { return 3; }
        \\    if le16[0] != 0xfe or le16[1] != 0xca { return 4; }
        \\    const bytes32: [6]u8 = [0x00, 0xca, 0xfe, 0xba, 0xbe, 0x00];
        \\    const expected: u32 = 0xcafebabe;
        \\    if binary.u32_from_be(bytes32[1..5]) != expected { return 5; }
        \\    const reverse: [6]u8 = [0x00, 0xbe, 0xba, 0xfe, 0xca, 0x00];
        \\    if binary.u32_from_le(reverse[1..5]) != expected { return 6; }
        \\    const be32 = binary.u32_to_be(expected);
        \\    const le32 = binary.u32_to_le(expected);
        \\    if be32[0] != 0xca or be32[3] != 0xbe { return 7; }
        \\    if le32[0] != 0xbe or le32[3] != 0xca { return 8; }
        \\    const zero16: [3]u8 = [0x00, 0, 0];
        \\    if binary.u16_from_be(zero16[1..3]) != 0 { return 9; }
        \\    const short16: [1]u8 = [0xca];
        \\    const rejected16 = binary.u16_from_be(short16[..]) catch (problem) {
        \\        if problem == BinaryError.truncated { return 10; }
        \\        return 11;
        \\    };
        \\    const ignored16 = rejected16;
        \\    const short32: [3]u8 = [0xca, 0xfe, 0xba];
        \\    const rejected32 = binary.u32_from_le(short32[..]) catch (problem) {
        \\        if problem == BinaryError.truncated { return 12; }
        \\        return 13;
        \\    };
        \\    const ignored32 = rejected32;
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "binary_slices.cy", source, 0);
}
