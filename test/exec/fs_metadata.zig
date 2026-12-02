const std = @import("std");
const compat = @import("cyna").compat;
const helpers = @import("../helpers.zig");

fn metadataSource(root: []const u8, has_symlinks: bool) ![]u8 {
    const literal_root = try helpers.cynaPathLiteralAlloc(std.testing.allocator, root);
    defer std.testing.allocator.free(literal_root);
    const with_root = try std.mem.replaceOwned(
        u8,
        std.testing.allocator,
        @embedFile("fs_metadata_fixture.cy"),
        "__ROOT_PATH__",
        literal_root,
    );
    defer std.testing.allocator.free(with_root);
    return std.mem.replaceOwned(
        u8,
        std.testing.allocator,
        with_root,
        "__HAS_SYMLINKS__",
        if (has_symlinks) "true" else "false",
    );
}

test "native std.fs metadata and represented permissions" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const source = try metadataSource(root, false);
    defer std.testing.allocator.free(source);

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_fs_metadata.cy",
        source,
        42,
    );
}

test "native std.fs metadata distinguishes links from their targets" {
    if (@import("builtin").target.os.tag == .windows) return;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const target = try std.fs.path.join(std.testing.allocator, &.{ root, "metadata-link-target.txt" });
    defer std.testing.allocator.free(target);
    const link = try std.fs.path.join(std.testing.allocator, &.{ root, "metadata-link" });
    defer std.testing.allocator.free(link);
    const dangling = try std.fs.path.join(std.testing.allocator, &.{ root, "metadata-dangling" });
    defer std.testing.allocator.free(dangling);
    const missing_target = try std.fs.path.join(std.testing.allocator, &.{ root, "metadata-missing-target" });
    defer std.testing.allocator.free(missing_target);
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "metadata-link-target.txt", .data = "link data" });
    try compat.symLink(target, link, .{});
    try compat.symLink(missing_target, dangling, .{});

    const source = try metadataSource(root, true);
    defer std.testing.allocator.free(source);

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_fs_metadata_links.cy",
        source,
        42,
    );
}
