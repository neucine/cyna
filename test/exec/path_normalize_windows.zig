const std = @import("std");
const builtin = @import("builtin");
const helpers = @import("../helpers.zig");

test "native std.path normalize applies lexical Windows rules" {
    if (builtin.os.tag != .windows) return;
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_path_normalize_windows.cy",
        @embedFile("path_normalize_windows_fixture.cy"),
        42,
    );
}
