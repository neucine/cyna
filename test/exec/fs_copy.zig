const std = @import("std");
const compat = @import("cyna").compat;
const helpers = @import("../helpers.zig");

fn copySource(root: []const u8, has_symlinks: bool) ![]u8 {
    const literal_root = try helpers.cynaPathLiteralAlloc(std.testing.allocator, root);
    defer std.testing.allocator.free(literal_root);
    const with_root = try std.mem.replaceOwned(
        u8,
        std.testing.allocator,
        @embedFile("fs_copy_fixture.cy"),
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

test "native std.fs copy handles conflicts, replacement, and permissions" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const source = try copySource(root, false);
    defer std.testing.allocator.free(source);

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_fs_copy.cy",
        source,
        42,
    );
}

test "native std.fs copy follows source links and replaces destination links" {
    if (@import("builtin").target.os.tag == .windows) return;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const source_target = try std.fs.path.join(std.testing.allocator, &.{ root, "copy-source-target.txt" });
    defer std.testing.allocator.free(source_target);
    const source_link = try std.fs.path.join(std.testing.allocator, &.{ root, "copy-source-link" });
    defer std.testing.allocator.free(source_link);
    const destination_target = try std.fs.path.join(std.testing.allocator, &.{ root, "copy-destination-target.txt" });
    defer std.testing.allocator.free(destination_target);
    const destination_link = try std.fs.path.join(std.testing.allocator, &.{ root, "copy-destination-link" });
    defer std.testing.allocator.free(destination_link);
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "copy-source-target.txt", .data = "link source" });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "copy-destination-target.txt", .data = "keep target" });
    try compat.symLink(source_target, source_link, .{});
    try compat.symLink(destination_target, destination_link, .{});

    const source = try copySource(root, true);
    defer std.testing.allocator.free(source);

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_fs_copy_links.cy",
        source,
        42,
    );
}
