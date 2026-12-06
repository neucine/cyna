const std = @import("std");

const compiler = @import("cyna").compiler;
const compat = @import("cyna").compat;
const helpers = @import("../helpers.zig");

test "print surface type-checks through bundled std.prelude helpers" {
    const source =
        \\fn main(): i32 {
        \\    print("hello");
        \\    println(42);
        \\    return 0;
        \\}
    ;

    try helpers.expectSemanticSuccess(std.testing.allocator, "print_prelude_semantic_success", source);
}

test "interpolated strings reject unsupported hole types" {
    const source =
        \\struct Point {
        \\    pub x: i32;
        \\}
        \\
        \\fn main(): i32 {
        \\    const point = Point { x: 1 };
        \\    const msg = $"point={point}";
        \\    return 0;
        \\}
    ;

    try helpers.expectSemanticFailedMessage(std.testing.allocator, "interpolation_rejects_array", source, "cannot interpolate value of type");
}

test "interpolation lowers through intrinsic identities" {
    const allocator = std.testing.allocator;
    const source =
        \\import std.fmt;
        \\import { FormatSpec } from std.fmt;
        \\
        \\fn main(): i32 {
        \\    var buffer: [32]u8 = [];
        \\    const answer: i32 = 42;
        \\    const value = $"value={answer}";
        \\    const direct = fmt.format(buffer[..], $"value={answer}") catch (problem) => 0;
        \\    const options = FormatSpec {};
        \\    const explicit = fmt.format(buffer[..], $"value={answer}", options) catch (problem) => 0;
        \\    return (value.len() + direct + explicit) as i32;
        \\}
    ;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = source });
    const root_path = try compat.tmpDirRealpathAlloc(allocator, &tmp, "main.cy");
    defer allocator.free(root_path);

    var loaded = try compiler.loader.loadProgram(allocator, root_path);
    defer loaded.deinit(allocator);
    const module = try compiler.sema.buildSirWithOptions(allocator, "interpolation_intrinsic_identity", loaded.program, .{});
    defer module.deinit(allocator);

    var saw_interpolate = false;
    var interpolate_into_count: usize = 0;
    var format_count: usize = 0;
    for (module.expr_metadata) |entry| switch (entry.expr.*) {
        .interpolated_string => {
            if (entry.metadata.intrinsic_id == .std_interpolate) saw_interpolate = true;
        },
        .call => |call| if (call.intrinsic_id) |intrinsic_id| switch (intrinsic_id) {
            .std_interpolate_into => interpolate_into_count += 1,
            .std_fmt_format => format_count += 1,
            else => {},
        },
        else => {},
    };

    try std.testing.expect(saw_interpolate);
    try std.testing.expectEqual(@as(usize, 1), interpolate_into_count);
    try std.testing.expectEqual(@as(usize, 1), format_count);
}

test "interpolation intrinsics are not callable from source" {
    const source =
        \\import std.fmt;
        \\
        \\fn main(): i32 {
        \\    var buffer: [8]u8 = [];
        \\    const count = fmt.interpolate_into(buffer[..], "plain") catch (problem) => 0;
        \\    return count as i32;
        \\}
    ;

    try helpers.expectLoadedSemanticFailedMessage(
        std.testing.allocator,
        "interpolate_into_not_callable",
        source,
        "struct `std.fmt` has no namespace function `interpolate_into`",
    );
}

test "string plus is rejected in favor of interpolation" {
    const source =
        \\fn main(): i32 {
        \\    const name = "ada";
        \\    const msg = "hello " + name;
        \\    return 0;
        \\}
    ;

    try helpers.expectSemanticFailedMessage(std.testing.allocator, "string_plus_rejected", source, "string concatenation with `+` is not supported");
}

test "print rejects unsupported value types" {
    const source =
        \\fn main(): i32 {
        \\    print([1, 2]);
        \\    return 0;
        \\}
    ;

    try helpers.expectSemanticFailed(std.testing.allocator, "print_rejects_array", source);
}

test "println requires exactly one argument" {
    const source =
        \\fn main(): i32 {
        \\    println();
        \\    return 0;
        \\}
    ;

    try helpers.expectSemanticFailedMessage(std.testing.allocator, "println_arity", source, "builtin `println` expects exactly one argument");
}

test "print rejects format arguments in favor of interpolation" {
    const source =
        \\fn main(): i32 {
        \\    const value = 42;
        \\    print("value=%d", value);
        \\    return 0;
        \\}
    ;

    try helpers.expectSemanticFailedMessage(std.testing.allocator, "print_rejects_format_args", source, "builtin `print` expects exactly one argument; use interpolation for formatted output");
}

test "top-level print name is reserved" {
    const source =
        \\fn print(text: string): void {
        \\}
        \\
        \\fn main(): i32 {
        \\    return 0;
        \\}
    ;

    try helpers.expectSemanticFailedMessage(std.testing.allocator, "reserved_print_name", source, "function name `print` is reserved for the builtin print surface");
}
