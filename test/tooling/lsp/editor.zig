const std = @import("std");
const compat = @import("cyna").compat;
const document_links = @import("cyna").lsp.document_links;
const folding = @import("cyna").lsp.folding;
const formatting = @import("cyna").lsp.formatting;
const inlay_hints = @import("cyna").lsp.inlay_hints;
const session_mod = @import("cyna").lsp.session;
const signature_help = @import("cyna").lsp.signature_help;
const symbols = @import("cyna").lsp.symbols;

const Position = struct {
    line: usize,
    character: usize,
};

test "lsp formatting returns one full-document edit" {
    const text = "fn main():i32{return 0;}\n";
    const json = try formatting.editsJson(std.testing.allocator, "/workspace/main.cy", text);
    defer std.testing.allocator.free(json);

    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    const edits = parsed.value.array;
    try std.testing.expectEqual(@as(usize, 1), edits.items.len);
    const edit = edits.items[0].object;
    try std.testing.expect(std.mem.indexOf(u8, edit.get("newText").?.string, "fn main(): i32") != null);
}

test "lsp folding returns AST block ranges" {
    const text =
        \\struct User {
        \\    name: string;
        \\}
        \\fn main(): void {
        \\    return;
        \\}
        \\
    ;
    const json = try folding.rangesJson(std.testing.allocator, text);
    defer std.testing.allocator.free(json);
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    try std.testing.expect(parsed.value.array.items.len >= 2);
}

test "lsp document links point imports at loaded source files" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try compat.dirWriteFile(tmp.dir, .{
        .sub_path = "util.cy",
        .data = "pub fn answer(): i32 { return 42; }\n",
    });
    const text =
        \\import .util;
        \\fn main(): i32 { return util.answer(); }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/editor-links/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;

    const json = try document_links.fromSemanticSnapshotJson(std.testing.allocator, snapshot);
    defer std.testing.allocator.free(json);
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    const links = parsed.value.array;
    try std.testing.expectEqual(@as(usize, 1), links.items.len);
    try std.testing.expect(std.mem.endsWith(u8, links.items[0].object.get("target").?.string, "util.cy"));
    const range = links.items[0].object.get("range").?.object;
    try std.testing.expectEqual(@as(i64, 7), range.get("start").?.object.get("character").?.integer);
    try std.testing.expectEqual(@as(i64, 12), range.get("end").?.object.get("character").?.integer);
}

test "lsp document link covers every import path segment" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try compat.dirMakePath(tmp.dir, "pkg");
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "pkg/util.cy", .data = "pub fn answer(): i32 { return 42; }\n" });
    const text = "import .pkg.util;\nfn main(): i32 { return util.answer(); }\n";
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);
    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/editor-links/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const json = try document_links.fromSemanticSnapshotJson(std.testing.allocator, snapshot);
    defer std.testing.allocator.free(json);
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    const links = parsed.value.array.items;
    try std.testing.expectEqual(@as(usize, 1), links.len);
    const range = links[0].object.get("range").?.object;
    try std.testing.expectEqual(@as(i64, 7), range.get("start").?.object.get("character").?.integer);
    try std.testing.expectEqual(@as(i64, 16), range.get("end").?.object.get("character").?.integer);
}

test "lsp hover calls a flags declaration flags" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\flags Mode: i32 { read = 2, write = 4 }
        \\fn main(): i32 { const mode: Mode = Mode.read; return 0; }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);
    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/flags-hover/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const json = try symbols.hoverFromSemanticSnapshotJson(std.testing.allocator, text, snapshot, null, 1, 29);
    defer std.testing.allocator.free(json);
    try std.testing.expect(std.mem.indexOf(u8, json, "flags Mode") != null);
    try std.testing.expect(std.mem.indexOf(u8, json, "enum Mode") == null);
}

test "lsp signature help resolves calls and argument position" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\/// Adds two values.
        \\fn add(a: i32, b: i32): i32 { return a + b; }
        \\fn main(): i32 { return add(1, 2); }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    const incomplete = "fn add(a: i32, b: i32): i32 { return a + b; }\nfn main(): i32 { return add(1, \n";
    const position = positionAt(incomplete, "add(1, ", "add(1, ".len);
    const json = try signature_help.json(
        std.testing.allocator,
        path,
        incomplete,
        position.line,
        position.character,
    );
    defer std.testing.allocator.free(json);
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    const result = parsed.value.object;
    try std.testing.expectEqual(@as(i64, 1), result.get("activeParameter").?.integer);
    const signatures = result.get("signatures").?.array;
    try std.testing.expectEqual(@as(usize, 1), signatures.items.len);
    try std.testing.expect(std.mem.startsWith(u8, signatures.items[0].object.get("label").?.string, "fn add("));
    try std.testing.expectEqualStrings("Adds two values.", signatures.items[0].object.get("documentation").?.object.get("value").?.string);
}

test "lsp inlay hints show inferred local types" {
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
    const uri = "file:///workspace/editor-hints/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const parsed = (try session.parsedDocument(uri, path)).?;
    const snapshot = (try session.semanticDocument(uri, path, true)).?;

    const json = try inlay_hints.hintsJson(
        std.testing.allocator,
        parsed.program,
        snapshot.hover_facts,
        .{ .start_line = 0, .end_line = 4 },
    );
    defer std.testing.allocator.free(json);
    const value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer value.deinit();
    const hints = value.value.array;
    try std.testing.expectEqual(@as(usize, 1), hints.items.len);
    try std.testing.expect(std.mem.startsWith(u8, hints.items[0].object.get("label").?.string, ": "));
    try std.testing.expectEqual(@as(i64, 1), hints.items[0].object.get("kind").?.integer);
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
