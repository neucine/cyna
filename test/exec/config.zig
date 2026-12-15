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
        \\        const label_value = label.get();
        \\        if label_value != original {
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

test "native std.config supports every allowed value type" {
    const source =
        \\import std.config;
        \\import { ConfigError, Schema, Setting, load } from std.config;
        \\import { setenv } from std.process;
        \\
        \\const flag: Setting<bool> = {
        \\    env_name: "CYNA_CONFIG_ALL_BOOL",
        \\    default_value: false,
        \\};
        \\const value_i8: Setting<i8> = {
        \\    env_name: "CYNA_CONFIG_ALL_I8",
        \\    default_value: -8,
        \\};
        \\const value_i16: Setting<i16> = {
        \\    env_name: "CYNA_CONFIG_ALL_I16",
        \\    default_value: -16,
        \\};
        \\const value_i32: Setting<i32> = {
        \\    env_name: "CYNA_CONFIG_ALL_I32",
        \\    default_value: -32,
        \\};
        \\const value_i64: Setting<i64> = {
        \\    env_name: "CYNA_CONFIG_ALL_I64",
        \\    default_value: -64,
        \\};
        \\const value_isize: Setting<isize> = {
        \\    env_name: "CYNA_CONFIG_ALL_ISIZE",
        \\    default_value: -7,
        \\};
        \\const value_u8: Setting<u8> = {
        \\    env_name: "CYNA_CONFIG_ALL_U8",
        \\    default_value: 8,
        \\};
        \\const value_u16: Setting<u16> = {
        \\    env_name: "CYNA_CONFIG_ALL_U16",
        \\    default_value: 16,
        \\};
        \\const value_u32: Setting<u32> = {
        \\    env_name: "CYNA_CONFIG_ALL_U32",
        \\    default_value: 32,
        \\};
        \\const value_u64: Setting<u64> = {
        \\    env_name: "CYNA_CONFIG_ALL_U64",
        \\    default_value: 64,
        \\};
        \\const value_usize: Setting<usize> = {
        \\    env_name: "CYNA_CONFIG_ALL_USIZE",
        \\    default_value: 7,
        \\};
        \\const value_f32: Setting<f32> = {
        \\    env_name: "CYNA_CONFIG_ALL_F32",
        \\    default_value: 0.0,
        \\};
        \\const value_f64: Setting<f64> = {
        \\    env_name: "CYNA_CONFIG_ALL_F64",
        \\    default_value: 0.0,
        \\};
        \\const text: Setting<string> = {
        \\    env_name: "CYNA_CONFIG_ALL_STRING",
        \\    default_value: "default",
        \\};
        \\
        \\fn schema(builder: &const Schema): void ! ConfigError {
        \\    builder.add(&flag)!;
        \\    builder.add(&value_i8)!;
        \\    builder.add(&value_i16)!;
        \\    builder.add(&value_i32)!;
        \\    builder.add(&value_i64)!;
        \\    builder.add(&value_isize)!;
        \\    builder.add(&value_u8)!;
        \\    builder.add(&value_u16)!;
        \\    builder.add(&value_u32)!;
        \\    builder.add(&value_u64)!;
        \\    builder.add(&value_usize)!;
        \\    builder.add(&value_f32)!;
        \\    builder.add(&value_f64)!;
        \\    builder.add(&text)!;
        \\    return;
        \\}
        \\
        \\fn put(key: string, value: string): bool {
        \\    setenv(key, value) catch (problem) {
        \\        const ignored = problem;
        \\        return false;
        \\    };
        \\    return true;
        \\}
        \\
        \\fn main(): i32 {
        \\    if not put("CYNA_CONFIG_ALL_BOOL", "yes") or
        \\        not put("CYNA_CONFIG_ALL_I8", "-8") or
        \\        not put("CYNA_CONFIG_ALL_I16", "-16") or
        \\        not put("CYNA_CONFIG_ALL_I32", "-32") or
        \\        not put("CYNA_CONFIG_ALL_I64", "-64") or
        \\        not put("CYNA_CONFIG_ALL_ISIZE", "-7") or
        \\        not put("CYNA_CONFIG_ALL_U8", "8") or
        \\        not put("CYNA_CONFIG_ALL_U16", "16") or
        \\        not put("CYNA_CONFIG_ALL_U32", "32") or
        \\        not put("CYNA_CONFIG_ALL_U64", "64") or
        \\        not put("CYNA_CONFIG_ALL_USIZE", "7") or
        \\        not put("CYNA_CONFIG_ALL_F32", "1.5") or
        \\        not put("CYNA_CONFIG_ALL_F64", "2.5") or
        \\        not put("CYNA_CONFIG_ALL_STRING", "hello") {
        \\        return 1;
        \\    }
        \\    load(schema) catch (problem) {
        \\        return 2;
        \\    };
        \\    if not flag.get() or value_i8.get() != -8 or
        \\        value_i16.get() != -16 or
        \\        value_i32.get() != -32 or value_i64.get() != -64 or
        \\        value_isize.get() != -7 or value_u8.get() != 8 or
        \\        value_u16.get() != 16 or value_u32.get() != 32 or
        \\        value_u64.get() != 64 or value_usize.get() != 7 or
        \\        value_f32.get() != 1.5 or value_f64.get() != 2.5 or
        \\        text.get() != "hello" {
        \\        return 3;
        \\    }
        \\    flag.set(false);
        \\    value_i8.set(8);
        \\    value_i16.set(16);
        \\    value_i32.set(32);
        \\    value_i64.set(64);
        \\    value_isize.set(7);
        \\    value_u8.set(9);
        \\    value_u16.set(17);
        \\    value_u32.set(33);
        \\    value_u64.set(65);
        \\    value_usize.set(8);
        \\    value_f32.set(3.5);
        \\    value_f64.set(4.5);
        \\    text.set("updated");
        \\    if flag.get() or value_i8.get() != 8 or
        \\        value_i16.get() != 16 or
        \\        value_i32.get() != 32 or value_i64.get() != 64 or
        \\        value_isize.get() != 7 or value_u8.get() != 9 or
        \\        value_u16.get() != 17 or value_u32.get() != 33 or
        \\        value_u64.get() != 65 or value_usize.get() != 8 or
        \\        value_f32.get() != 3.5 or value_f64.get() != 4.5 or
        \\        text.get() != "updated" {
        \\        return 4;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_config_all_types.cy",
        source,
        42,
    );
}

test "std.config rejects unsupported setting types" {
    const source =
        \\import std.config;
        \\
        \\struct Unsupported {
        \\    value: i32;
        \\}
        \\
        \\const bad: config.Setting<Unsupported> = {
        \\    env_name: "CYNA_CONFIG_UNSUPPORTED",
        \\    default_value: Unsupported { value: 1 },
        \\};
        \\
        \\fn main(): i32 {
        \\    return 0;
        \\}
    ;

    try helpers.expectLoadedSemanticFailedMessage(
        std.testing.allocator,
        "native_config_unsupported_type.cy",
        source,
        "closed generic set `std.config.ConfigValue`",
    );
}

test "native std.config string get remains valid across set and refresh" {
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
        \\    const kept = name.get();
        \\    if kept != first {
        \\        return 3;
        \\    }
        \\    name.set("local");
        \\    if name.get() != "local" {
        \\        return 4;
        \\    }
        \\    if kept != first {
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
        \\    if kept != first {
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
