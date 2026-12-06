const std = @import("std");
const compat = @import("cyna").compat;
const references = @import("cyna").lsp.references;
const session_mod = @import("cyna").lsp.session;

const Position = struct {
    line: usize,
    character: usize,
};

test "lsp references resolve local bindings without name-only matches" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\fn main(): i32 {
        \\    var count = 1;
        \\    count = count + 1;
        \\    const counter = count;
        \\    return count + counter;
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/references-local/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const position = positionAt(text, "count = count", "count".len);

    const json = try references.referencesJson(
        std.testing.allocator,
        snapshot,
        path,
        position.line,
        position.character,
        true,
    );
    defer std.testing.allocator.free(json);
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    try std.testing.expectEqual(@as(usize, 5), parsed.value.array.items.len);

    const renamed = try references.renameJson(
        std.testing.allocator,
        snapshot,
        path,
        position.line,
        position.character,
        "total",
    );
    defer std.testing.allocator.free(renamed);
    const rename_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, renamed, .{});
    defer rename_value.deinit();
    const changes = rename_value.value.object.get("changes").?.object;
    try std.testing.expectEqual(@as(usize, 1), changes.count());
    for (changes.values()) |edits| {
        try std.testing.expectEqual(@as(usize, 5), edits.array.items.len);
        for (edits.array.items) |edit| {
            try std.testing.expectEqualStrings("total", edit.object.get("newText").?.string);
        }
    }
}

test "lsp references and rename span loaded modules" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const util_text = "pub fn answer(): i32 { return 42; }\n";
    const main_text =
        \\import .util;
        \\fn main(): i32 { return util.answer(); }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "util.cy", .data = util_text });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = main_text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/references-modules/main.cy";
    _ = try session.putDocument(uri, 1, main_text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const position = positionAt(main_text, "util.answer", "util.".len);

    const json = try references.referencesJson(
        std.testing.allocator,
        snapshot,
        path,
        position.line,
        position.character,
        true,
    );
    defer std.testing.allocator.free(json);
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    try std.testing.expectEqual(@as(usize, 2), parsed.value.array.items.len);
    var saw_util = false;
    var saw_main = false;
    for (parsed.value.array.items) |item| {
        const item_uri = item.object.get("uri").?.string;
        if (std.mem.endsWith(u8, item_uri, "util.cy")) saw_util = true;
        if (std.mem.endsWith(u8, item_uri, "main.cy")) saw_main = true;
    }
    try std.testing.expect(saw_util and saw_main);

    const renamed = try references.renameJson(
        std.testing.allocator,
        snapshot,
        path,
        position.line,
        position.character,
        "value",
    );
    defer std.testing.allocator.free(renamed);
    const rename_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, renamed, .{});
    defer rename_value.deinit();
    const changes = rename_value.value.object.get("changes").?.object;
    try std.testing.expectEqual(@as(usize, 2), changes.count());
}

test "lsp rename rejects invalid and duplicate declarations" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\fn first(): i32 { return 1; }
        \\fn second(): i32 { return 2; }
        \\fn main(): i32 { return first(); }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/references-rename/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const position = positionAt(text, "fn first", "fn ".len);

    try std.testing.expectError(
        error.InvalidName,
        references.renameJson(std.testing.allocator, snapshot, path, position.line, position.character, "fn"),
    );
    try std.testing.expectError(
        error.DuplicateName,
        references.renameJson(std.testing.allocator, snapshot, path, position.line, position.character, "second"),
    );
}

fn positionAt(text: []const u8, needle: []const u8, delta: usize) Position {
    const index = std.mem.indexOf(u8, text, needle).? + delta;
    var line: usize = 0;
    var line_start: usize = 0;
    for (text[0..index], 0..) |byte, offset| {
        if (byte == '\n') {
            line += 1;
            line_start = offset + 1;
        }
    }
    return .{ .line = line, .character = index - line_start };
}
