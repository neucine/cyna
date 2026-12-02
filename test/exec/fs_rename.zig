const std = @import("std");
const compat = @import("cyna").compat;
const helpers = @import("../helpers.zig");

test "native std.fs rename replaces files and rejects directory replacement" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const literal_root = try helpers.cynaPathLiteralAlloc(std.testing.allocator, root);
    defer std.testing.allocator.free(literal_root);
    const source = try std.mem.replaceOwned(u8, std.testing.allocator, @embedFile("fs_rename_fixture.cy"), "__ROOT_PATH__", literal_root);
    defer std.testing.allocator.free(source);

    try helpers.expectNativeSourceExitCode(std.testing.allocator, "native_std_fs_rename.cy", source, 42);
}

test "native std.fs rename moves and replaces symbolic links as entries" {
    if (@import("builtin").target.os.tag == .windows) return;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const target = try std.fs.path.join(std.testing.allocator, &.{ root, "target.txt" });
    defer std.testing.allocator.free(target);
    const source_link = try std.fs.path.join(std.testing.allocator, &.{ root, "source-link" });
    defer std.testing.allocator.free(source_link);
    const other_target = try std.fs.path.join(std.testing.allocator, &.{ root, "other-target.txt" });
    defer std.testing.allocator.free(other_target);
    const destination_link = try std.fs.path.join(std.testing.allocator, &.{ root, "destination-link" });
    defer std.testing.allocator.free(destination_link);
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "target.txt", .data = "target" });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "other-target.txt", .data = "other" });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "replacement.txt", .data = "replacement" });
    try compat.symLink(target, source_link, .{});
    try compat.symLink(other_target, destination_link, .{});

    const literal_root = try helpers.cynaPathLiteralAlloc(std.testing.allocator, root);
    defer std.testing.allocator.free(literal_root);
    const source = try std.mem.replaceOwned(u8, std.testing.allocator, @embedFile("fs_rename_links_fixture.cy"), "__ROOT_PATH__", literal_root);
    defer std.testing.allocator.free(source);
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "native_std_fs_rename_links.cy", source, 42);
}
