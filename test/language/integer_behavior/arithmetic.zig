const std = @import("std");

const helpers = @import("../../helpers.zig");

fn expectExit(comptime name: []const u8, source: []const u8, expected: i64) !void {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "native_" ++ name ++ ".cy", source, expected);
}

fn expectFailure(comptime name: []const u8, source: []const u8, message: []const u8) !void {
    var scratch = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer scratch.deinit();
    try helpers.test_exec.expectNativeSourceFailureMessage(scratch.allocator(), "native_" ++ name ++ ".cy", source, message);
}

test "signed addition traps on overflow" {
    const source =
        \\fn main(): i32 {
        \\    var a: i32 = 2147483647;
        \\    var b: i32 = 1;
        \\    const sum = a + b;
        \\    return sum as i32;
        \\}
    ;

    try expectFailure("checked_add_overflow", source, "cyna integer overflow");
}

test "signed subtraction traps on overflow" {
    const source =
        \\fn main(): i32 {
        \\    var a: i64 = -9223372036854775807 - 1;
        \\    var b: i64 = 1;
        \\    const value = a - b;
        \\    return value as i32;
        \\}
    ;

    try expectFailure("checked_sub_overflow", source, "cyna integer overflow");
}

test "signed multiplication traps on overflow" {
    const source =
        \\fn main(): i32 {
        \\    var a: i32 = 50000;
        \\    var b: i32 = 50000;
        \\    const value = a * b;
        \\    return value;
        \\}
    ;

    try expectFailure("checked_mul_overflow", source, "cyna integer overflow");
}

test "unsigned addition traps on overflow" {
    const source =
        \\fn main(): i32 {
        \\    var a: u32 = 4294967295;
        \\    var b: u32 = 1;
        \\    const sum = a + b;
        \\    return sum as i32;
        \\}
    ;

    try expectFailure("checked_uadd_overflow", source, "cyna integer overflow");
}

test "unsigned subtraction traps on underflow" {
    const source =
        \\fn main(): i32 {
        \\    var a: u32 = 0;
        \\    var b: u32 = 1;
        \\    const value = a - b;
        \\    return value as i32;
        \\}
    ;

    try expectFailure("checked_usub_underflow", source, "cyna integer overflow");
}

test "unsigned multiplication traps on overflow" {
    const source =
        \\fn main(): i32 {
        \\    var a: u32 = 4294967295;
        \\    var b: u32 = 2;
        \\    const value = a * b;
        \\    return value as i32;
        \\}
    ;

    try expectFailure("checked_umul_overflow", source, "cyna integer overflow");
}

test "wrapping addition, subtraction, and multiplication do not trap" {
    const source =
        \\fn main(): i32 {
        \\    var max_i32: i32 = 2147483647;
        \\    var one_i32: i32 = 1;
        \\    const wrapped_sum = max_i32 +% one_i32;
        \\    if wrapped_sum != -2147483648 { return 1; }
        \\
        \\    var min_i32: i32 = -2147483648;
        \\    const wrapped_diff = min_i32 -% one_i32;
        \\    if wrapped_diff != 2147483647 { return 2; }
        \\
        \\    var big: i32 = 50000;
        \\    const wrapped_product = big *% big;
        \\    if wrapped_product != -1794967296 { return 3; }
        \\
        \\    var max_u32: u32 = 4294967295;
        \\    var one_u32: u32 = 1;
        \\    const wrapped_uadd = max_u32 +% one_u32;
        \\    if wrapped_uadd != 0 { return 4; }
        \\    return 0;
        \\}
    ;

    try expectExit("wrap_arithmetic", source, 0);
}

test "division by zero traps" {
    const source =
        \\fn main(): i32 {
        \\    var a: i32 = 10;
        \\    var b: i32 = 0;
        \\    const value = a / b;
        \\    return value;
        \\}
    ;

    try expectFailure("div_by_zero", source, "cyna integer division by zero");
}

test "remainder by zero traps" {
    const source =
        \\fn main(): i32 {
        \\    var a: u32 = 10;
        \\    var b: u32 = 0;
        \\    const value = a % b;
        \\    return value as i32;
        \\}
    ;

    try expectFailure("mod_by_zero", source, "cyna integer division by zero");
}

test "signed minimum divided by negative one traps" {
    const source =
        \\fn main(): i32 {
        \\    var a: i32 = -2147483648;
        \\    var b: i32 = -1;
        \\    const value = a / b;
        \\    return value;
        \\}
    ;

    try expectFailure("div_min_neg_one", source, "cyna integer overflow");
}

test "signed minimum remainder by negative one traps" {
    const source =
        \\fn main(): i32 {
        \\    var a: i64 = -9223372036854775807 - 1;
        \\    var b: i64 = -1;
        \\    const value = a % b;
        \\    return value as i32;
        \\}
    ;

    try expectFailure("mod_min_neg_one", source, "cyna integer overflow");
}

test "in-range arithmetic still produces correct results" {
    const source =
        \\fn main(): i32 {
        \\    var max_i32: i32 = 2147483647;
        \\    var zero_i32: i32 = 0;
        \\    if max_i32 + zero_i32 != 2147483647 { return 1; }
        \\    if max_i32 - max_i32 != 0 { return 2; }
        \\
        \\    var min_i32: i32 = -2147483648;
        \\    var two_i32: i32 = 2;
        \\    if min_i32 / two_i32 != -1073741824 { return 3; }
        \\    if min_i32 % two_i32 != 0 { return 4; }
        \\    if min_i32 * zero_i32 != 0 { return 5; }
        \\
        \\    var max_u32: u32 = 4294967295;
        \\    var two_u32: u32 = 2;
        \\    if max_u32 % two_u32 != 1 { return 6; }
        \\    if max_u32 / two_u32 != 2147483647 { return 7; }
        \\    return 0;
        \\}
    ;

    try expectExit("checked_arithmetic_in_range", source, 0);
}
