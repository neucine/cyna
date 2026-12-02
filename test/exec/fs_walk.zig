const std = @import("std");
const builtin = @import("builtin");
const compat = @import("cyna").compat;
const helpers = @import("../helpers.zig");

fn sourceFor(root: []const u8, has_symlinks: bool, is_unix: bool) ![]u8 {
    const literal_root = try helpers.cynaPathLiteralAlloc(std.testing.allocator, root);
    defer std.testing.allocator.free(literal_root);
    const with_root = try std.mem.replaceOwned(
        u8,
        std.testing.allocator,
        @embedFile("fs_walk_fixture.cy"),
        "__ROOT_PATH__",
        literal_root,
    );
    defer std.testing.allocator.free(with_root);
    const with_symlinks = try std.mem.replaceOwned(
        u8,
        std.testing.allocator,
        with_root,
        "__HAS_SYMLINKS__",
        if (has_symlinks) "true" else "false",
    );
    defer std.testing.allocator.free(with_symlinks);
    return std.mem.replaceOwned(
        u8,
        std.testing.allocator,
        with_symlinks,
        "__UNIX__",
        if (is_unix) "true" else "false",
    );
}

test "native std.fs walk is incremental, depth first, and owns cleanup" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirMakePath(tmp.dir, "walk-tree/alpha");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "walk-tree/alpha/alpha.txt", .data = "alpha" });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "walk-tree/beta.txt", .data = "beta" });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "walk-file.txt", .data = "file" });
    try compat.dirMakePath(tmp.dir, "link-target");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "link-target/linked.txt", .data = "target" });
    try compat.dirMakePath(tmp.dir, "walk-error-tree/locked");

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const target = try std.fs.path.join(std.testing.allocator, &.{ root, "link-target" });
    defer std.testing.allocator.free(target);
    const link = try std.fs.path.join(std.testing.allocator, &.{ root, "walk-tree", "directory-link" });
    defer std.testing.allocator.free(link);
    const has_symlinks = builtin.os.tag != .windows;
    if (has_symlinks) try compat.symLink(target, link, .{});

    const source = try sourceFor(root, has_symlinks, builtin.os.tag != .windows);
    defer std.testing.allocator.free(source);

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_fs_walk.cy",
        source,
        42,
    );
}
