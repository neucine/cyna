const std = @import("std");
const compat = @import("cyna").compat;
const helpers = @import("../helpers.zig");

test "native std.fs remove reports missing files and leaves directories to rmdir" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const literal_root = try helpers.cynaPathLiteralAlloc(std.testing.allocator, root);
    defer std.testing.allocator.free(literal_root);
    const source = try std.mem.replaceOwned(
        u8,
        std.testing.allocator,
        @embedFile("fs_remove_fixture.cy"),
        "__ROOT_PATH__",
        literal_root,
    );
    defer std.testing.allocator.free(source);

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_fs_remove.cy",
        source,
        42,
    );
}

test "native std.fs remove deletes a symbolic link without deleting its target" {
    if (@import("builtin").target.os.tag == .windows) return;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const target = try std.fs.path.join(std.testing.allocator, &.{ root, "link-target.txt" });
    defer std.testing.allocator.free(target);
    const link = try std.fs.path.join(std.testing.allocator, &.{ root, "link-entry" });
    defer std.testing.allocator.free(link);
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "link-target.txt", .data = "target" });
    try compat.symLink(target, link, .{});

    const literal_root = try helpers.cynaPathLiteralAlloc(std.testing.allocator, root);
    defer std.testing.allocator.free(literal_root);
    const source = try std.mem.replaceOwned(
        u8,
        std.testing.allocator,
        @embedFile("fs_remove_fixture.cy"),
        "__ROOT_PATH__",
        literal_root,
    );
    defer std.testing.allocator.free(source);

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_fs_remove_links.cy",
        source,
        42,
    );
}
