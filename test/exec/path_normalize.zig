const std = @import("std");
const helpers = @import("../helpers.zig");

test "native std.path normalize applies lexical Unix rules" {
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_path_normalize.cy",
        @embedFile("path_normalize_fixture.cy"),
        42,
    );
}
