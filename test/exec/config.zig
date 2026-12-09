const std = @import("std");
const helpers = @import("../helpers.zig");

test "native std.config loads, distinguishes absence and parse failure, and keeps frozen values" {
    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_config.cy",
        @embedFile("config_fixture.cy"),
        0,
    );
}
