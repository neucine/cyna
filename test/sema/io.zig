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

    try helpers.expectLoadedSemanticSuccess(std.testing.allocator, "print_prelude_semantic_success", source);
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

test "interpolation lowers through intrinsic identities without a format hook" {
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

    var interpolate_count: usize = 0;
    var interpolate_into_count: usize = 0;
    var format_count: usize = 0;
    for (module.expr_metadata) |entry| switch (entry.expr.*) {
        .call => |call| if (call.intrinsic_id) |intrinsic_id| switch (intrinsic_id) {
            .interpolate => interpolate_count += 1,
            .interpolate_into => interpolate_into_count += 1,
            else => {},
        } else if (std.mem.eql(u8, call.module_name, "std.fmt") and std.mem.startsWith(u8, call.callee, "format")) {
            format_count += 1;
        },
        else => {},
    };

    try std.testing.expect(interpolate_count >= 2);
    try std.testing.expectEqual(@as(usize, 0), interpolate_into_count);
    try std.testing.expectEqual(@as(usize, 2), format_count);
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

test "compiler intrinsic declarations are bodyless and unique" {
    const allocator = std.testing.allocator;
    const source =
        \\import std.fmt;
        \\import std.own;
        \\import std.simd;
        \\import std.slice;
        \\import std.sync;
        \\import std.thread;
        \\
        \\fn main(): i32 {
        \\    return 0;
        \\}
    ;

    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = source });
    const root_path = try compat.tmpDirRealpathAlloc(allocator, &tmp, "main.cy");
    defer allocator.free(root_path);

    var loaded = try compiler.loader.loadProgram(allocator, root_path);
    defer loaded.deinit(allocator);

    var seen = std.AutoHashMap(compiler.intrinsics.Id, void).init(allocator);
    defer seen.deinit();
    var declaration_count: usize = 0;
    for (loaded.program.functions) |function| {
        const intrinsic_name = function.intrinsic_name orelse continue;
        const intrinsic_id = compiler.intrinsics.resolveExplicit(intrinsic_name) orelse return error.TestUnexpectedResult;
        try std.testing.expectEqual(@as(usize, 0), function.body.len);
        try std.testing.expect(!seen.contains(intrinsic_id));
        try seen.put(intrinsic_id, {});
        declaration_count += 1;
    }

    var expected_count: usize = 0;
    for (compiler.intrinsics.definitions) |definition| {
        if (definition.intrinsic_name != null) expected_count += 1;
    }
    try std.testing.expectEqual(expected_count, declaration_count);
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

    try helpers.expectLoadedSemanticFailed(std.testing.allocator, "print_rejects_array", source);
}

test "println requires exactly one argument" {
    const source =
        \\fn main(): i32 {
        \\    println();
        \\    return 0;
        \\}
    ;

    try helpers.expectLoadedSemanticFailedMessage(std.testing.allocator, "println_arity", source, "builtin `println` expects exactly one argument");
}

test "print rejects format arguments in favor of interpolation" {
    const source =
        \\fn main(): i32 {
        \\    const value = 42;
        \\    print("value=%d", value);
        \\    return 0;
        \\}
    ;

    try helpers.expectLoadedSemanticFailedMessage(std.testing.allocator, "print_rejects_format_args", source, "builtin `print` expects exactly one argument; use interpolation for formatted output");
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

test "builtin methods carry a declaration identity" {
    const allocator = std.testing.allocator;
    const source =
        \\fn main(): i32 {
        \\    const text = "ada";
        \\    const len = text.len();
        \\    const empty = text.is_empty();
        \\    return 0;
        \\}
    ;

    const tokens = try compiler.lexer.lexAll(allocator, source);
    defer allocator.free(tokens);
    const program = try compiler.parser.parse(allocator, "builtin_method_decl_id.cy", source, tokens);
    defer program.deinit(allocator);
    const module = try compiler.sema.buildSir(allocator, "builtin_method_decl_id.cy", program);
    defer module.deinit(allocator);

    var len_decl_id: ?compiler.identity.DeclId = null;
    var empty_decl_id: ?compiler.identity.DeclId = null;
    for (module.expr_metadata) |entry| {
        const method_id = entry.metadata.builtin_method_id orelse continue;
        if (method_id == .string_len) {
            len_decl_id = entry.metadata.builtin_method_decl_id;
        } else if (method_id == .string_is_empty) {
            empty_decl_id = entry.metadata.builtin_method_decl_id;
        }
    }

    try std.testing.expect(len_decl_id != null);
    try std.testing.expect(empty_decl_id != null);
    try std.testing.expect(len_decl_id.? != empty_decl_id.?);
}
