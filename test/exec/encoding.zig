const std = @import("std");

const helpers = @import("../helpers.zig");

test "native std.encoding hex round trip and strict errors" {
    const source =
        \\import std.encoding;
        \\import std.crypto;
        \\import { HexError } from std.encoding;
        \\
        \\fn rejects_odd_length(): bool {
        \\    const ignored = encoding.decode_hex("abc") catch (problem) {
        \\        return problem == HexError.odd_length;
        \\    };
        \\    return false;
        \\}
        \\
        \\fn rejects_invalid_digit(): bool {
        \\    const ignored = encoding.decode_hex("0x") catch (problem) {
        \\        return problem == HexError.invalid_digit;
        \\    };
        \\    return false;
        \\}
        \\
        \\fn rejects_non_ascii(): bool {
        \\    const ignored = encoding.decode_hex("é") catch (problem) {
        \\        return problem == HexError.invalid_digit;
        \\    };
        \\    return false;
        \\}
        \\
        \\fn rejects_whitespace(): bool {
        \\    const ignored = encoding.decode_hex("aa b") catch (problem) {
        \\        return problem == HexError.invalid_digit;
        \\    };
        \\    return false;
        \\}
        \\
        \\fn main(): i32 {
        \\    const input: [5]u8 = [0, 1, 15, 16, 255];
        \\    const encoded = encoding.encode_hex(input[..]);
        \\    if encoded != "00010f10ff" { return 1; }
        \\
        \\    const decoded = encoding.decode_hex(encoded) catch (problem) {
        \\        const ignored = problem;
        \\        return 2;
        \\    };
        \\    if decoded.len() != 5 { return 3; }
        \\    if decoded[0] != 0 or decoded[1] != 1 or decoded[2] != 15 or decoded[3] != 16 or decoded[4] != 255 { return 4; }
        \\
        \\    const upper = encoding.decode_hex("00A1fF") catch (problem) {
        \\        const ignored = problem;
        \\        return 5;
        \\    };
        \\    if upper.len() != 3 { return 6; }
        \\    if upper[0] != 0 or upper[1] != 161 or upper[2] != 255 { return 7; }
        \\
        \\    const empty_encoded = encoding.encode_hex("".bytes());
        \\    if empty_encoded != "" { return 8; }
        \\    const empty_decoded = encoding.decode_hex("") catch (problem) {
        \\        const ignored = problem;
        \\        return 9;
        \\    };
        \\    if empty_decoded.len() != 0 { return 10; }
        \\
        \\    const digest = crypto.sha256("abc".bytes());
        \\    const digest_text = encoding.encode_hex(digest[..]);
        \\    if digest_text != "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" { return 11; }
        \\
        \\    if not rejects_odd_length() { return 12; }
        \\    if not rejects_invalid_digit() { return 13; }
        \\    if not rejects_non_ascii() { return 14; }
        \\    if not rejects_whitespace() { return 15; }
        \\    return 42;
        \\}
        \\
    ;

    try helpers.expectNativeSourceExitCode(std.testing.allocator, "native_std_encoding_hex.cy", source, 42);
}
