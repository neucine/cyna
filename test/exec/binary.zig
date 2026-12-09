const std = @import("std");
const helpers = @import("../helpers.zig");

test "binary conversion accepts slices and follows explicit byte order" {
    const source =
        \\import std.binary;
        \\import { BinaryError } from std.binary;
        \\fn main(): i32 {
        \\    const bytes16: [4]u8 = [0x00, 0xca, 0xfe, 0x00];
        \\    if (binary.from_be<u16>(bytes16[1..3]) catch (problem) { return 1; }) != 0xcafe { return 1; }
        \\    if (binary.from_le<u16>(bytes16[1..3]) catch (problem) { return 2; }) != 0xfeca { return 2; }
        \\    const be16 = binary.to_be<u16, 2>(0xcafe as u16) catch (problem) { return 3; };
        \\    const le16 = binary.to_le<u16, 2>(0xcafe as u16) catch (problem) { return 4; };
        \\    if be16[0] != 0xca or be16[1] != 0xfe { return 3; }
        \\    if le16[0] != 0xfe or le16[1] != 0xca { return 4; }
        \\    const bytes32: [6]u8 = [0x00, 0xca, 0xfe, 0xba, 0xbe, 0x00];
        \\    const expected: u32 = 0xcafebabe;
        \\    if (binary.from_be<u32>(bytes32[1..5]) catch (problem) { return 5; }) != expected { return 5; }
        \\    const reverse: [6]u8 = [0x00, 0xbe, 0xba, 0xfe, 0xca, 0x00];
        \\    if (binary.from_le<u32>(reverse[1..5]) catch (problem) { return 6; }) != expected { return 6; }
        \\    const be32 = binary.to_be<u32, 4>(expected) catch (problem) { return 7; };
        \\    const le32 = binary.to_le<u32, 4>(expected) catch (problem) { return 8; };
        \\    if be32[0] != 0xca or be32[3] != 0xbe { return 7; }
        \\    if le32[0] != 0xbe or le32[3] != 0xca { return 8; }
        \\    const zero16: [3]u8 = [0x00, 0, 0];
        \\    if (binary.from_be<u16>(zero16[1..3]) catch (problem) { return 9; }) != 0 { return 9; }
        \\    const short16: [1]u8 = [0xca];
        \\    if is_truncated16(short16[..]) == false { return 10; }
        \\    const short32: [3]u8 = [0xca, 0xfe, 0xba];
        \\    if is_truncated32(short32[..]) == false { return 12; }
        \\    return 0;
        \\}
        \\fn is_truncated16(bytes: []const u8): bool {
        \\    const value = binary.from_be<u16>(bytes) catch (problem) { return problem == BinaryError.truncated; };
        \\    return false;
        \\}
        \\fn is_truncated32(bytes: []const u8): bool {
        \\    const value = binary.from_le<u32>(bytes) catch (problem) { return problem == BinaryError.truncated; };
        \\    return false;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "binary_slices.cy", source, 0);
}
