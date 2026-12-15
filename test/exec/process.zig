const std = @import("std");
const helpers = @import("../helpers.zig");
const compat = @import("cyna").compat;

test "native std.process blocking helpers" {
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_process_run.cy",
        @embedFile("process_run_fixture.cy"),
        42,
    );
}

test "native std.process running handles" {
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_process_spawn.cy",
        @embedFile("process_spawn_fixture.cy"),
        42,
    );
}

test "native std.process environment snapshot" {
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_process_env.cy",
        @embedFile("process_env_fixture.cy"),
        0,
    );
}

test "native std.process args are cached, borrowed, and allocation-free after first use" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data =
        \\import std.process;
        \\
        \\extern c("cyna_rt_begin_alloc_counting") fn begin_alloc_counting(): void;
        \\extern c("cyna_rt_total_allocation_count") fn total_allocation_count(): c_llong;
        \\extern c("cyna_std_process_args_cache_build_count") fn args_cache_build_count(): c_llong;
        \\
        \\fn main(): i32 {
        \\    const first = process.args();
        \\    if first.len() != 3 {
        \\        return 1;
        \\    }
        \\    if first[1] != "sentinel" {
        \\        return 2;
        \\    }
        \\    if first[2] != "café" {
        \\        return 3;
        \\    }
        \\    begin_alloc_counting();
        \\    const before = total_allocation_count();
        \\    var index = 0;
        \\    while index < 256 {
        \\        const current = process.args();
        \\        if current.len() != 3 or current[1] != "sentinel" or current[2] != "café" {
        \\            return 4;
        \\        }
        \\        index = index + 1;
        \\    }
        \\    if total_allocation_count() != before {
        \\        return 5;
        \\    }
        \\    if args_cache_build_count() != 1 {
        \\        return 6;
        \\    }
        \\    return 42;
        \\}
    });

    const root_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(root_path);

    const exit_code = try helpers.test_exec.runNativeFileExitCodeWithArgv(
        std.testing.allocator,
        root_path,
        &.{ "sentinel", "café" },
    );
    try std.testing.expectEqual(@as(i64, 42), exit_code);
}

test "native std.process CommandBuilder chains allocate linearly" {
    const source =
        \\import std.process;
        \\import { ProcessError, Stdio } from std.process;
        \\
        \\extern c("cyna_rt_begin_alloc_counting") fn begin_alloc_counting(): void;
        \\extern c("cyna_rt_total_allocation_count") fn total_allocation_count(): c_llong;
        \\
        \\fn chain_allocations(count: usize): c_llong {
        \\    begin_alloc_counting();
        \\    const before = total_allocation_count();
        \\    var command = process.command("true");
        \\    var index = 0;
        \\    while index < count {
        \\        command = command.arg("x").env("KEY", "VALUE");
        \\        index = index + 1;
        \\    }
        \\    const allocations = total_allocation_count() - before;
        \\    if command.argv.len() != count or command.env_pairs.len() != count {
        \\        return -1;
        \\    }
        \\    return allocations;
        \\}
        \\
        \\fn batch_allocations(count: usize): c_llong {
        \\    begin_alloc_counting();
        \\    var values: List<string> = list<string>();
        \\    values.reserve(count);
        \\    var index = 0;
        \\    while index < count {
        \\        values.push("x");
        \\        index = index + 1;
        \\    }
        \\    const before = total_allocation_count();
        \\    const command = process.command("true").args(values.view());
        \\    const allocations = total_allocation_count() - before;
        \\    if command.argv.len() != count {
        \\        return -1;
        \\    }
        \\    return allocations;
        \\}
        \\
        \\fn main(): i32 {
        \\    const chain_half = chain_allocations(128);
        \\    const chain_full = chain_allocations(256);
        \\    if chain_half < 0 or chain_full < chain_half or
        \\       chain_full > chain_half * 2 + 32 {
        \\        return 1;
        \\    }
        \\    const batch_half = batch_allocations(128);
        \\    const batch_full = batch_allocations(256);
        \\    if batch_half < 0 or batch_full < batch_half or
        \\       batch_full > batch_half * 2 + 32 {
        \\        return 2;
        \\    }
        \\    const configured = process.command("true")
        \\        .arg("one")
        \\        .cwd(".")
        \\        .clear_env()
        \\        .env("KEY", "VALUE")
        \\        .stdin(Stdio.null)
        \\        .stdout(Stdio.null)
        \\        .stderr(Stdio.null);
        \\    if not configured.clear_env_flag or
        \\       configured.cwd_path is none or
        \\       configured.stdin_mode != Stdio.null or
        \\       configured.stdout_mode != Stdio.null or
        \\       configured.stderr_mode != Stdio.null or
        \\       not configured.stdin_configured or
        \\       not configured.stdout_configured or
        \\       not configured.stderr_configured {
        \\        return 3;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_process_builder_allocations.cy",
        source,
        42,
    );
}
