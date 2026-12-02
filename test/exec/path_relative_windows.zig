const std = @import("std");
const builtin = @import("builtin");
const helpers = @import("../helpers.zig");

test "native std.path relative applies lexical Windows rules" {
    if (builtin.os.tag != .windows) return;
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_path_relative_windows.cy",
        @embedFile("path_relative_windows_fixture.cy"),
        42,
    );
}
