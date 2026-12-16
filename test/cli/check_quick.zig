const std = @import("std");
const helpers = @import("check_helpers.zig");
const compat = helpers.compat;
const DiagnosticFormat = @TypeOf((@as(@import("check_api").check.CheckOptions, .{})).diagnostic_format);

test "check command accepts project directory manifest entry" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirMakePath(tmp.dir, "src");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "cyna.toml", .data =
        \\name = "check-project"
        \\src = "src"
        \\entry = "src/main.cy"
        \\
    });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/main.cy", .data =
        \\import .util;
        \\
        \\fn main(): i32 {
        \\    return util.answer();
        \\}
        \\
    });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/util.cy", .data =
        \\pub fn answer(): i32 {
        \\    return 42;
        \\}
        \\
    });

    const root_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root_path);

    try helpers.expectCheckSuccess(root_path);
}

test "check command reports parse diagnostics for invalid project source" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirMakePath(tmp.dir, "src");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "cyna.toml", .data =
        \\name = "parse-invalid"
        \\src = "src"
        \\entry = "src/main.cy"
        \\
    });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/main.cy", .data =
        \\fn main(): i32 {
        \\    const value = ;
        \\    return 0;
        \\}
        \\
    });

    const root_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root_path);

    try helpers.expectCheckFailure(root_path, "expected expression");
}

test "check command reports ordered independent parser errors" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\broken_one
        \\fn valid(): i32 { return 1; }
        \\broken_two
        \\fn main(): i32 { return valid(); }
        \\
    });
    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    const check_api = @import("check_api");
    var outcome = try check_api.check.checkCommand(std.testing.allocator, source_path, .{
        .diagnostic_format = .human,
    });
    defer outcome.deinit(std.testing.allocator);
    switch (outcome) {
        .success => return error.TestUnexpectedResult,
        .reported_failure => |text| {
            try std.testing.expectEqual(@as(usize, 2), std.mem.count(u8, text, "error[E-parse_syntax]"));
            const first = std.mem.indexOf(u8, text, "1 | broken_one") orelse return error.TestUnexpectedResult;
            const second = std.mem.indexOf(u8, text, "3 | broken_two") orelse return error.TestUnexpectedResult;
            try std.testing.expect(first < second);
        },
    }
}

test "check command reports semantic diagnostics for invalid project source" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirMakePath(tmp.dir, "src");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "cyna.toml", .data =
        \\name = "semantic-invalid"
        \\src = "src"
        \\entry = "src/main.cy"
        \\
    });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/main.cy", .data =
        \\fn main(): i32 {
        \\    return "oops";
        \\}
        \\
    });

    const root_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root_path);

    try helpers.expectCheckFailure(root_path, "type mismatch: expected i32, got string");
}

test "check command attributes cross-module handoff diagnostics to the source module" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirMakePath(tmp.dir, "src");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "cyna.toml", .data =
        \\name = "cross-module-diagnostic"
        \\src = "src"
        \\entry = "src/main.cy"
        \\
    });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/main.cy", .data =
        \\import .runtime;
        \\
        \\fn main(): i32 {
        \\    return 0;
        \\}
        \\
    });
    const root_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root_path);

    const cases = [_]struct {
        source: []const u8,
        location: []const u8,
        excerpt: []const u8,
        compact: []const u8,
        message: []const u8,
    }{
        .{
            .source =
            \\import { TaskGroup } from std.thread;
            \\
            \\struct Owner { group: TaskGroup; }
            \\
            \\pub fn settle(value: &Owner): void {
            \\    value.group.finish();
            \\}
            \\
            ,
            .location = "src/runtime.cy:6:17",
            .excerpt = "6 |     value.group.finish();",
            .compact = "src/runtime.cy:6:17:23: error:",
            .message = "cannot hand off an owned value as a method receiver through a borrowed place",
        },
        .{
            .source =
            \\import { TaskGroup } from std.thread;
            \\
            \\struct Owner { group: TaskGroup; }
            \\
            \\pub fn settle(value: ?Owner): void {
            \\    if value is actual {
            \\        actual.group.finish();
            \\    }
            \\}
            \\
            ,
            .location = "src/runtime.cy:7:9",
            .excerpt = "7 |         actual.group.finish();",
            .compact = "src/runtime.cy:7:9:15: error:",
            .message = "cannot consume concurrency handle through a projected place",
        },
        .{
            .source =
            \\import { TaskGroup } from std.thread;
            \\
            \\struct Owner { group: TaskGroup; }
            \\
            \\fn consume(group: TaskGroup): void {}
            \\pub fn settle(value: &Owner): void {
            \\    consume(value.group);
            \\}
            \\
            ,
            .location = "src/runtime.cy:7:13",
            .excerpt = "7 |     consume(value.group);",
            .compact = "src/runtime.cy:7:13:18: error:",
            .message = "cannot hand off an owned value as a function argument through a borrowed place",
        },
    };

    const check_api = @import("check_api");
    for (cases) |case| {
        try compat.dirWriteFile(tmp.dir, .{
            .sub_path = "src/runtime.cy",
            .data = case.source,
        });
        for ([_]DiagnosticFormat{ .human, .compact }) |format| {
            var outcome = try check_api.check.checkCommand(std.testing.allocator, root_path, .{
                .diagnostic_format = format,
            });
            defer outcome.deinit(std.testing.allocator);
            switch (outcome) {
                .success => return error.TestUnexpectedResult,
                .reported_failure => |text| {
                    try std.testing.expect(std.mem.indexOf(u8, text, case.location) != null);
                    try std.testing.expect(std.mem.indexOf(u8, text, case.message) != null);
                    try std.testing.expect(std.mem.indexOf(u8, text, "src/main.cy:") == null);
                    if (format == .human) {
                        try std.testing.expect(std.mem.indexOf(u8, text, case.excerpt) != null);
                    } else {
                        try std.testing.expect(std.mem.indexOf(u8, text, case.compact) != null);
                    }
                },
            }
        }
    }
}

test "check command reports standalone semantic diagnostics" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\fn main(): i32 {
        \\    return "oops";
        \\}
        \\
    });

    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    try helpers.expectCheckFailure(source_path, "type mismatch: expected i32, got string");
}

test "check command explains the capturing callable refactor boundary" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\fn apply(value: i32, callback: fn(i32): i32): i32 {
        \\    return callback(value);
        \\}
        \\
        \\fn main(): i32 {
        \\    const bias = 1;
        \\    return apply(41, |value| {
        \\        return value + bias;
        \\    });
        \\}
        \\
    });

    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    try helpers.expectCheckFailure(
        source_path,
        "pass the lambda directly to a `(...) => R` parameter, or store explicit context beside the function pointer",
    );
}

test "check command defaults to source excerpts" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\fn main(): i32 {
        \\    return "oops";
        \\}
        \\
    });

    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    const check_api = @import("check_api");
    var outcome = try check_api.check.checkCommand(std.testing.allocator, source_path, .{});
    defer outcome.deinit(std.testing.allocator);
    switch (outcome) {
        .success => return error.TestUnexpectedResult,
        .reported_failure => |text| {
            try std.testing.expect(std.mem.indexOf(u8, text, "error[E-type_mismatch]: type mismatch: expected i32, got string") != null);
            try std.testing.expect(std.mem.indexOf(u8, text, "2 |     return \"oops\";") != null);
            try std.testing.expect(std.mem.indexOf(u8, text, "^~~~~~") != null);
        },
    }
}

test "try is an ordinary identifier" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\struct Box { value: i32; }
        \\enum Fault { bad; }
        \\fn try(value: i32): i32 { return value; }
        \\fn fail(): i32!Fault { throw Fault.bad; }
        \\fn named_call(): i32 { return try(42); }
        \\fn named_field(): i32 {
        \\    const try = Box { value: 42 };
        \\    return try.value;
        \\}
        \\fn named_index(): i32 {
        \\    const try = [2]i32 [41, 42];
        \\    return try[1];
        \\}
        \\fn named_postfix(): i32!Fault {
        \\    const try = fail();
        \\    return try!;
        \\}
        \\fn run(): i32!Fault {
        \\    const try = fail()!;
        \\    if try + 1 == 0 { return 0; }
        \\    return try;
        \\}
        \\fn main(): i32 { return 0; }
        \\
    });

    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    const check_api = @import("check_api");
    var outcome = try check_api.check.checkCommand(std.testing.allocator, source_path, .{});
    defer outcome.deinit(std.testing.allocator);
    switch (outcome) {
        .success => |success| {
            try std.testing.expect(success.function_count >= 8);
            try std.testing.expectEqual(@as(usize, 0), success.warnings.len);
        },
        .reported_failure => |text| {
            std.debug.print("{s}", .{text});
            return error.TestUnexpectedResult;
        },
    }
}

test "postfix bang does not warn" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\enum Fault { bad; }
        \\fn fail(): i32!Fault { throw Fault.bad; }
        \\fn run(): i32!Fault { return fail()!; }
        \\fn main(): i32 { return 0; }
        \\
    });

    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    const check_api = @import("check_api");
    var outcome = try check_api.check.checkCommand(std.testing.allocator, source_path, .{});
    defer outcome.deinit(std.testing.allocator);
    switch (outcome) {
        .success => |success| {
            try std.testing.expect(success.function_count != 0);
            try std.testing.expectEqual(@as(usize, 0), success.warnings.len);
        },
        .reported_failure => |text| {
            std.debug.print("{s}", .{text});
            return error.TestUnexpectedResult;
        },
    }
}

test "bundled std sources check without warnings" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\import std.time;
        \\
        \\fn main(): i32 {
        \\    return 0;
        \\}
        \\
    });

    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    const check_api = @import("check_api");
    var outcome = try check_api.check.checkCommand(std.testing.allocator, source_path, .{});
    defer outcome.deinit(std.testing.allocator);
    switch (outcome) {
        .success => |success| {
            try std.testing.expectEqual(@as(usize, 0), success.warnings.len);
        },
        .reported_failure => |text| {
            std.debug.print("{s}", .{text});
            return error.TestUnexpectedResult;
        },
    }
}

test "prefix try fails compilation" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\enum Fault { bad; }
        \\fn fail(): i32!Fault { throw Fault.bad; }
        \\fn run(): i32!Fault { return try fail(); }
        \\fn main(): i32 { return 0; }
        \\
    });

    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    const result = try compat.runProcess(std.testing.allocator, .{
        .argv = &.{ "zig", "build", "run", "--", "check", source_path },
    });
    defer {
        std.testing.allocator.free(result.stdout);
        std.testing.allocator.free(result.stderr);
    }
    try std.testing.expect(result.term.exited != 0);
    try std.testing.expect(std.mem.indexOf(u8, result.stderr, "error[") != null);
    try std.testing.expect(std.mem.indexOf(u8, result.stderr, "prefix `try` is no longer supported; write `value!` after the fallible expression") != null);
}
