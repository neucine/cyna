const std = @import("std");
const compat = @import("cyna").compat;
const code_actions = @import("cyna").lsp.code_actions;
const session_mod = @import("cyna").lsp.session;

test "lsp auto-import offers public functions and types from the source root" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try compat.dirMakePath(tmp.dir, "src");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/util.cy", .data =
        \\pub fn answer(): i32 { return 42; }
        \\pub struct Thing { value: i32; }
        \\fn hidden(): i32 { return 0; }
        \\
    });
    const text = "fn main(): i32 { return answer(); }\n";
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "src/main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/auto-import/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const json = try code_actions.json(std.testing.allocator, path, text, snapshot);
    defer std.testing.allocator.free(json);
    const value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer value.deinit();
    try std.testing.expectEqual(@as(usize, 1), value.value.array.items.len);
    const action = value.value.array.items[0].object;
    try std.testing.expectEqualStrings("Import answer from .util", action.get("title").?.string);
    const amended = try applyFirstEdit(std.testing.allocator, text, value.value.array.items[0]);
    defer std.testing.allocator.free(amended);
    _ = try session.putDocument(uri, 2, amended);
    const checked = (try session.semanticDocument(uri, path, false)).?;
    try std.testing.expectEqual(@as(usize, 0), checked.diagnostics.len);
}

test "lsp auto-import covers public types and values but not private declarations" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try compat.dirMakePath(tmp.dir, "src");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/util.cy", .data =
        \\pub struct Thing { value: i32; }
        \\pub const Answer: i32 = 42;
        \\fn hidden(): i32 { return 0; }
        \\
    });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "src/main.cy");
    defer std.testing.allocator.free(path);
    const cases = [_]struct { text: []const u8, title: ?[]const u8 }{
        .{ .text = "fn consume(value: Thing): i32 { return 0; }\n", .title = "Import Thing from .util" },
        .{ .text = "fn main(): i32 { return Answer; }\n", .title = "Import Answer from .util" },
        .{ .text = "fn main(): i32 { return hidden(); }\n", .title = null },
    };
    for (cases) |case| {
        try compat.dirWriteFile(tmp.dir, .{ .sub_path = "src/main.cy", .data = case.text });
        var session = session_mod.Session.init(std.testing.allocator);
        defer session.deinit();
        const uri = "file:///workspace/auto-import/main.cy";
        _ = try session.putDocument(uri, 1, case.text);
        const snapshot = (try session.semanticDocument(uri, path, true)).?;
        const json = try code_actions.json(std.testing.allocator, path, case.text, snapshot);
        defer std.testing.allocator.free(json);
        const value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
        defer value.deinit();
        if (case.title) |title| {
            try std.testing.expectEqual(@as(usize, 1), value.value.array.items.len);
            try std.testing.expectEqualStrings(title, value.value.array.items[0].object.get("title").?.string);
        } else {
            try std.testing.expectEqual(@as(usize, 0), value.value.array.items.len);
        }
    }
}

test "lsp code actions offer a protocol method stub" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\protocol Writer {
        \\    fn write(self: &Self, bytes: string): i32;
        \\}
        \\struct FileWriter {}
        \\impl FileWriter: Writer {}
        \\fn main(): i32 { return 0; }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);
    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/protocol-stub/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const json = try code_actions.json(std.testing.allocator, path, text, snapshot);
    defer std.testing.allocator.free(json);
    const value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer value.deinit();
    try std.testing.expectEqual(@as(usize, 1), value.value.array.items.len);
    try std.testing.expectEqualStrings("Implement Writer.write", value.value.array.items[0].object.get("title").?.string);
    const amended = try applyFirstEdit(std.testing.allocator, text, value.value.array.items[0]);
    defer std.testing.allocator.free(amended);
    _ = try session.putDocument(uri, 2, amended);
    const checked = (try session.semanticDocument(uri, path, false)).?;
    try std.testing.expectEqual(@as(usize, 0), checked.diagnostics.len);
}

test "lsp code actions offer missing enum switch arm" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\enum Color { red, blue }
        \\fn main(): i32 {
        \\    const color = Color.red;
        \\    switch color {
        \\        Color.red => { return 1; }
        \\    }
        \\    return 0;
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);
    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/switch-arm/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const json = try code_actions.json(std.testing.allocator, path, text, snapshot);
    defer std.testing.allocator.free(json);
    const value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer value.deinit();
    try std.testing.expectEqual(@as(usize, 1), value.value.array.items.len);
    try std.testing.expectEqualStrings("Add missing switch arm Color.blue", value.value.array.items[0].object.get("title").?.string);
    const amended = try applyFirstEdit(std.testing.allocator, text, value.value.array.items[0]);
    defer std.testing.allocator.free(amended);
    _ = try session.putDocument(uri, 2, amended);
    const checked = (try session.semanticDocument(uri, path, false)).?;
    try std.testing.expectEqual(@as(usize, 0), checked.diagnostics.len);
}

test "lsp code actions offer missing union payload arm" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\union Token {
        \\    ident: string;
        \\    eof;
        \\}
        \\fn main(): i32 {
        \\    const token: Token = .eof;
        \\    switch token {
        \\        .eof => { return 1; }
        \\    }
        \\    return 0;
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);
    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/union-arm/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const json = try code_actions.json(std.testing.allocator, path, text, snapshot);
    defer std.testing.allocator.free(json);
    const value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer value.deinit();
    try std.testing.expectEqual(@as(usize, 1), value.value.array.items.len);
    try std.testing.expectEqualStrings("Add missing switch arm .ident", value.value.array.items[0].object.get("title").?.string);
    const amended = try applyFirstEdit(std.testing.allocator, text, value.value.array.items[0]);
    defer std.testing.allocator.free(amended);
    _ = try session.putDocument(uri, 2, amended);
    const checked = (try session.semanticDocument(uri, path, false)).?;
    try std.testing.expectEqual(@as(usize, 0), checked.diagnostics.len);
}

test "lsp code actions offer missing type union arm" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\struct KeyEvent { code: i32; }
        \\struct MouseEvent { x: i32; }
        \\union Event = KeyEvent | MouseEvent;
        \\fn score(event: Event): i32 {
        \\    switch event {
        \\        KeyEvent(key) => { return key.code; }
        \\    }
        \\}
        \\fn main(): i32 { return score(KeyEvent { code: 42 }); }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);
    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/type-union-arm/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const json = try code_actions.json(std.testing.allocator, path, text, snapshot);
    defer std.testing.allocator.free(json);
    const value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer value.deinit();
    try std.testing.expectEqual(@as(usize, 1), value.value.array.items.len);
    try std.testing.expectEqualStrings("Add missing switch arm MouseEvent", value.value.array.items[0].object.get("title").?.string);
    const amended = try applyFirstEdit(std.testing.allocator, text, value.value.array.items[0]);
    defer std.testing.allocator.free(amended);
    _ = try session.putDocument(uri, 2, amended);
    const checked = (try session.semanticDocument(uri, path, false)).?;
    try std.testing.expectEqual(@as(usize, 0), checked.diagnostics.len);
}

fn applyFirstEdit(allocator: std.mem.Allocator, text: []const u8, action: std.json.Value) ![]u8 {
    const changes = action.object.get("edit").?.object.get("changes").?.object;
    var iterator = changes.iterator();
    const edit = iterator.next().?.value_ptr.array.items[0].object;
    const start = edit.get("range").?.object.get("start").?.object;
    const line: usize = @intCast(start.get("line").?.integer);
    const character: usize = @intCast(start.get("character").?.integer);
    var offset: usize = 0;
    var current_line: usize = 0;
    while (offset < text.len and current_line < line) : (offset += 1) {
        if (text[offset] == '\n') current_line += 1;
    }
    offset += character;
    return std.mem.concat(allocator, u8, &.{ text[0..offset], edit.get("newText").?.string, text[offset..] });
}
