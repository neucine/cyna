const std = @import("std");
const builtin = @import("builtin");
const compat = @import("cyna").compat;
const helpers = @import("../helpers.zig");

fn pathLiteral(path: []const u8) ![]u8 {
    return helpers.cynaPathLiteralAlloc(std.testing.allocator, path);
}

fn replace(source: []const u8, needle: []const u8, value: []const u8) ![]u8 {
    return std.mem.replaceOwned(u8, std.testing.allocator, source, needle, value);
}

test "native std.fs canonicalize resolves existing paths" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "canonical.txt", .data = "canonical" });
    try compat.dirMakePath(tmp.dir, "canonical-dir");

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const canonical_root = try compat.cwdRealpathAlloc(std.testing.allocator, root);
    defer std.testing.allocator.free(canonical_root);
    const file = try std.fs.path.join(std.testing.allocator, &.{ canonical_root, "canonical.txt" });
    defer std.testing.allocator.free(file);
    const directory = try std.fs.path.join(std.testing.allocator, &.{ canonical_root, "canonical-dir" });
    defer std.testing.allocator.free(directory);
    const literal_root = try pathLiteral(root);
    defer std.testing.allocator.free(literal_root);
    const literal_file = try pathLiteral(file);
    defer std.testing.allocator.free(literal_file);
    const literal_directory = try pathLiteral(directory);
    defer std.testing.allocator.free(literal_directory);

    const with_root = try replace(@embedFile("fs_canonicalize_fixture.cy"), "__ROOT_PATH__", literal_root);
    defer std.testing.allocator.free(with_root);
    const with_file = try replace(with_root, "__FILE_PATH__", literal_file);
    defer std.testing.allocator.free(with_file);
    const with_directory = try replace(with_file, "__DIRECTORY_PATH__", literal_directory);
    defer std.testing.allocator.free(with_directory);
    const with_platform = try replace(
        with_directory,
        "__HAS_SYMLINKS__",
        if (builtin.os.tag == .windows) "false" else "true",
    );
    defer std.testing.allocator.free(with_platform);
    const source = try replace(
        with_platform,
        "__UNIX__",
        if (builtin.os.tag == .windows) "false" else "true",
    );
    defer std.testing.allocator.free(source);

    if (builtin.os.tag != .windows) {
        const target = try std.fs.path.join(std.testing.allocator, &.{ root, "canonical.txt" });
        defer std.testing.allocator.free(target);
        const file_link = try std.fs.path.join(std.testing.allocator, &.{ root, "canonical-link.txt" });
        defer std.testing.allocator.free(file_link);
        const directory_link = try std.fs.path.join(std.testing.allocator, &.{ root, "canonical-directory-link" });
        defer std.testing.allocator.free(directory_link);
        const dangling = try std.fs.path.join(std.testing.allocator, &.{ root, "canonical-dangling" });
        defer std.testing.allocator.free(dangling);
        const missing_target = try std.fs.path.join(std.testing.allocator, &.{ root, "canonical-missing-target" });
        defer std.testing.allocator.free(missing_target);
        const cycle_a = try std.fs.path.join(std.testing.allocator, &.{ root, "canonical-cycle-a" });
        defer std.testing.allocator.free(cycle_a);
        const cycle_b = try std.fs.path.join(std.testing.allocator, &.{ root, "canonical-cycle-b" });
        defer std.testing.allocator.free(cycle_b);
        try compat.symLink(target, file_link, .{});
        try compat.symLink(directory, directory_link, .{});
        try compat.symLink(missing_target, dangling, .{});
        try compat.symLink(cycle_b, cycle_a, .{});
        try compat.symLink(cycle_a, cycle_b, .{});
    }

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_std_fs_canonicalize.cy",
        source,
        42,
    );
}
