const std = @import("std");
const compat = @import("cyna").compat;
const presentation = @import("cyna").lsp.presentation;
const session_mod = @import("cyna").lsp.session;
const workspace_symbols = @import("cyna").lsp.workspace_symbols;

test "lsp workspace symbols scan declarations and filter by query" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try compat.dirMakePath(tmp.dir, "src");
    try compat.dirWriteFile(tmp.dir, .{
        .sub_path = "src/api.cy",
        .data =
        \\struct User {
        \\    name: string;
        \\    fn greet(self: &const User): string { return self.name; }
        \\}
        \\enum Color { red, blue }
        \\const Answer = 42;
        \\fn helper(): i32 { return Answer; }
        \\
        ,
    });
    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();

    const method_json = try workspace_symbols.json(std.testing.allocator, root, "greet", &session);
    defer std.testing.allocator.free(method_json);
    const method_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, method_json, .{});
    defer method_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), method_value.value.array.items.len);
    const method = method_value.value.array.items[0].object;
    try std.testing.expectEqualStrings("greet", method.get("name").?.string);
    try std.testing.expectEqualStrings("User", method.get("containerName").?.string);
    try std.testing.expectEqual(@as(i64, 6), method.get("kind").?.integer);
    try std.testing.expect(std.mem.endsWith(u8, method.get("location").?.object.get("uri").?.string, "src/api.cy"));

    const enum_json = try workspace_symbols.json(std.testing.allocator, root, "red", &session);
    defer std.testing.allocator.free(enum_json);
    const enum_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, enum_json, .{});
    defer enum_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), enum_value.value.array.items.len);
    const enum_case = enum_value.value.array.items[0].object;
    try std.testing.expectEqualStrings("red", enum_case.get("name").?.string);
    try std.testing.expectEqualStrings("Color", enum_case.get("containerName").?.string);
    try std.testing.expectEqual(@as(i64, 22), enum_case.get("kind").?.integer);

    const qualified_json = try workspace_symbols.json(std.testing.allocator, root, "User.greet", &session);
    defer std.testing.allocator.free(qualified_json);
    const qualified_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, qualified_json, .{});
    defer qualified_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), qualified_value.value.array.items.len);
}

test "lsp workspace symbols skip cache and generated folders" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "visible.cy", .data = "fn Visible(): i32 { return 1; }\n" });
    inline for ([_][]const u8{ ".zig-cache", "zig-out", "node_modules" }) |directory| {
        try compat.dirMakePath(tmp.dir, directory);
        const file_path = directory ++ "/hidden.cy";
        try compat.dirWriteFile(tmp.dir, .{
            .sub_path = file_path,
            .data = "fn Hidden(): i32 { return 0; }\n",
        });
    }
    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();

    const hidden_json = try workspace_symbols.json(std.testing.allocator, root, "Hidden", &session);
    defer std.testing.allocator.free(hidden_json);
    const hidden_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, hidden_json, .{});
    defer hidden_value.deinit();
    try std.testing.expectEqual(@as(usize, 0), hidden_value.value.array.items.len);

    const visible_json = try workspace_symbols.json(std.testing.allocator, root, "visible", &session);
    defer std.testing.allocator.free(visible_json);
    const visible_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, visible_json, .{});
    defer visible_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), visible_value.value.array.items.len);
}

test "lsp workspace symbols prefer unsaved editor buffers" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const disk_text = "fn DiskOnly(): i32 { return 1; }\n";
    const buffer_text = "fn BufferOnly(): i32 { return 2; }\n";
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = disk_text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);
    const root = std.fs.path.dirname(path).?;
    const uri = try presentation.pathToUriAlloc(std.testing.allocator, path);
    defer std.testing.allocator.free(uri);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    _ = try session.putDocument(uri, 1, buffer_text);
    try session.bindDocumentPath(uri, path);

    const buffer_json = try workspace_symbols.json(std.testing.allocator, root, "BufferOnly", &session);
    defer std.testing.allocator.free(buffer_json);
    const buffer_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, buffer_json, .{});
    defer buffer_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), buffer_value.value.array.items.len);

    const disk_json = try workspace_symbols.json(std.testing.allocator, root, "DiskOnly", &session);
    defer std.testing.allocator.free(disk_json);
    const disk_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, disk_json, .{});
    defer disk_value.deinit();
    try std.testing.expectEqual(@as(usize, 0), disk_value.value.array.items.len);
}
