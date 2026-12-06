const std = @import("std");
const compat = @import("cyna").compat;
const session_mod = @import("cyna").lsp.session;
const type_definition = @import("cyna").lsp.type_definition;

const Position = struct {
    line: usize,
    character: usize,
};

test "lsp type definition resolves inferred local types" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\struct User {
        \\    id: i32;
        \\}
        \\fn main(): void {
        \\    const user = User { id: 1 };
        \\    return;
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/type-definition/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const position = positionAt(text, "const user", "const ".len);
    const json = try type_definition.typeDefinitionJson(
        std.testing.allocator,
        snapshot,
        position.line,
        position.character,
    );
    defer std.testing.allocator.free(json);

    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    const range = parsed.value.object.get("range").?.object;
    try std.testing.expectEqual(@as(i64, 0), range.get("start").?.object.get("line").?.integer);
    try std.testing.expectEqual(@as(i64, 7), range.get("start").?.object.get("character").?.integer);
    try std.testing.expectEqual(@as(i64, 11), range.get("end").?.object.get("character").?.integer);
}

test "lsp type definition follows imported type declarations" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const util_text =
        \\pub struct User {
        \\    pub id: i32;
        \\}
        \\
    ;
    const main_text =
        \\import .util;
        \\fn main(): void {
        \\    const user: util.User = util.User { id: 1 };
        \\    return;
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "util.cy", .data = util_text });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = main_text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/type-definition-import/main.cy";
    _ = try session.putDocument(uri, 1, main_text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const position = positionAt(main_text, "const user", "const ".len);
    const json = try type_definition.typeDefinitionJson(
        std.testing.allocator,
        snapshot,
        position.line,
        position.character,
    );
    defer std.testing.allocator.free(json);

    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    try std.testing.expect(std.mem.endsWith(
        u8,
        parsed.value.object.get("uri").?.string,
        "util.cy",
    ));
}

test "lsp type definition returns null for primitive values" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\fn main(): void {
        \\    const count = 1;
        \\    return;
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/type-definition-primitive/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const position = positionAt(text, "const count", "const ".len);
    const json = try type_definition.typeDefinitionJson(
        std.testing.allocator,
        snapshot,
        position.line,
        position.character,
    );
    defer std.testing.allocator.free(json);
    try std.testing.expectEqualStrings("null", json);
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
