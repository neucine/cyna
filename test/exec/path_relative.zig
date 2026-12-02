const std = @import("std");
const helpers = @import("../helpers.zig");

test "native std.path relative applies lexical Unix rules" {
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_path_relative.cy",
        @embedFile("path_relative_fixture.cy"),
        42,
    );
}
