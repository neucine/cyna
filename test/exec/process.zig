const std = @import("std");
const helpers = @import("../helpers.zig");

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
