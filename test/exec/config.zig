const std = @import("std");
const helpers = @import("../helpers.zig");
const compat = @import("cyna").compat;

fn appendConfigBulkFixture(allocator: std.mem.Allocator, out: *std.ArrayListUnmanaged(u8)) !void {
    try out.appendSlice(allocator,
        \\import std.config;
        \\import { ConfigError, Schema, Setting, load } from std.config;
        \\
        \\
    );
    var index: usize = 0;
    while (index < 256) : (index += 1) {
        const declaration = try std.fmt.allocPrint(
            allocator,
            "const s{d}: Setting<usize> = {{ env_name: \"CYNA_CONFIG_BULK_{d}\", default_value: {d} }};\n",
            .{ index, index, index },
        );
        defer allocator.free(declaration);
        try out.appendSlice(allocator, declaration);
    }
    try out.appendSlice(allocator,
        \\
        \\const label: Setting<string> = {
        \\    env_name: "CYNA_CONFIG_BULK_LABEL",
        \\    default_value: "original",
        \\};
        \\
        \\fn schema(builder: &const Schema): void ! ConfigError {
        \\
    );
    index = 0;
    while (index < 256) : (index += 1) {
        const add = try std.fmt.allocPrint(allocator, "    builder.add(&s{d})!;\n", .{index});
        defer allocator.free(add);
        try out.appendSlice(allocator, add);
    }
    try out.appendSlice(allocator,
        \\    builder.add(&label)!;
        \\    return;
        \\}
        \\
        \\extern c("cyna_rt_begin_alloc_counting") fn begin_alloc_counting(): void;
        \\extern c("cyna_rt_total_allocation_count") fn total_allocation_count(): c_llong;
        \\
        \\fn main(): i32 {
        \\    const original = "original";
        \\    load(schema) catch (problem) {
        \\        return (problem as i32) + 1;
        \\    };
        \\    begin_alloc_counting();
        \\    const before = total_allocation_count();
        \\    var round: usize = 0;
        \\    while round < 8 {
        \\
    );
    index = 0;
    while (index < 256) : (index += 1) {
        const read = try std.fmt.allocPrint(allocator, "        if s{d}.get() != {d} {{ return 10; }}\n", .{ index, index });
        defer allocator.free(read);
        try out.appendSlice(allocator, read);
    }
    try out.appendSlice(allocator,
        \\        const held = label.get_shared();
        \\        if not held.borrow().equal(&original) {
        \\            return 11;
        \\        }
        \\        round = round + 1;
        \\    }
        \\    if total_allocation_count() != before {
        \\        return 12;
        \\    }
        \\    return 42;
        \\}
    );
}

test "native std.config shares a typed cache and keeps mutations in memory" {
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_config.cy",
        @embedFile("config_fixture.cy"),
        0,
    );
}

test "native std.config settings are usable across modules after loading" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "settings.cy", .data =
        \\import std.config;
        \\
        \\pub const workers: config.Setting<usize> = {
        \\    env_name: "CYNA_CONFIG_CROSS_WORKERS",
        \\    default_value: 1,
        \\};
        \\
        \\fn schema(builder: &const config.Schema): void ! config.ConfigError {
        \\    builder.add(&workers)!;
        \\    return;
        \\}
        \\
        \\pub fn load(): void ! config.ConfigError {
        \\    return config.load(schema);
        \\}
    });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "service.cy", .data =
        \\import settings;
        \\
        \\pub fn worker_count(): usize {
        \\    return settings.workers.get();
        \\}
    });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\import settings;
        \\import service;
        \\import { setenv } from std.process;
        \\
        \\fn main(): i32 {
        \\    setenv("CYNA_CONFIG_CROSS_WORKERS", "8") catch (problem) {
        \\        const ignored = problem;
        \\        return 1;
        \\    };
        \\    settings.load() catch (problem) {
        \\        const ignored = problem;
        \\        return 2;
        \\    };
        \\    if service.worker_count() != 8 {
        \\        return 3;
        \\    }
        \\    settings.workers.set(5);
        \\    if service.worker_count() != 5 {
        \\        return 4;
        \\    }
        \\    return 42;
        \\}
    });

    const root_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(root_path);
    try helpers.expectNativeFileExitCode(std.testing.allocator, root_path, 42);
}

test "native std.config get_shared keeps values alive across set and refresh" {
    const source =
        \\import std.config;
        \\import { ConfigError, Schema, Setting, load, refresh } from std.config;
        \\import { setenv } from std.process;
        \\
        \\const name: Setting<string> = {
        \\    env_name: "CYNA_CONFIG_SHARED_NAME",
        \\    default_value: "default",
        \\};
        \\
        \\fn schema(builder: &const Schema): void ! ConfigError {
        \\    builder.add(&name)!;
        \\    return;
        \\}
        \\
        \\fn main(): i32 {
        \\    const first = "first";
        \\    setenv("CYNA_CONFIG_SHARED_NAME", "first") catch (problem) {
        \\        return 1;
        \\    };
        \\    load(schema) catch (problem) {
        \\        return (problem as i32) + 2;
        \\    };
        \\    const kept = name.get_shared();
        \\    if not kept.borrow().equal(&first) {
        \\        return 3;
        \\    }
        \\    name.set("local");
        \\    if name.get() != "local" {
        \\        return 4;
        \\    }
        \\    if not kept.borrow().equal(&first) {
        \\        return 5;
        \\    }
        \\    setenv("CYNA_CONFIG_SHARED_NAME", "refreshed") catch (problem) {
        \\        return 6;
        \\    };
        \\    refresh(schema) catch (problem) {
        \\        return (problem as i32) + 7;
        \\    };
        \\    if name.get() != "refreshed" {
        \\        return 8;
        \\    }
        \\    if not kept.borrow().equal(&first) {
        \\        return 9;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_config_shared_lifetime.cy",
        source,
        42,
    );
}

test "native std.config indexed reads stay allocation-free with a large schema" {
    var source: std.ArrayListUnmanaged(u8) = .empty;
    defer source.deinit(std.testing.allocator);
    try appendConfigBulkFixture(std.testing.allocator, &source);

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_config_large_schema.cy",
        source.items,
        42,
    );
}
