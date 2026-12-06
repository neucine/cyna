const std = @import("std");
const compat = @import("cyna").compat;
const implementation = @import("cyna").lsp.implementation;
const session_mod = @import("cyna").lsp.session;

const Position = struct {
    line: usize,
    character: usize,
};

test "lsp implementation resolves protocol methods and implementations" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\protocol Shape {
        \\    fn area(self: &const Self): i32;
        \\}
        \\struct Square {
        \\    side: i32;
        \\}
        \\struct Rect {
        \\    width: i32;
        \\    height: i32;
        \\}
        \\impl Square: Shape {
        \\    fn area(self: &const Square): i32 { return self.side * self.side; }
        \\}
        \\impl Rect: Shape {
        \\    fn area(self: &const Rect): i32 { return self.width * self.height; }
        \\}
        \\fn main(): i32 { return 0; }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/implementation/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const method_position = positionAt(text, "fn area", "fn ".len);
    const method_json = try implementation.implementationsJson(
        std.testing.allocator,
        snapshot,
        path,
        method_position.line,
        method_position.character,
    );
    defer std.testing.allocator.free(method_json);
    const method_locations = try parseLocations(method_json);
    defer method_locations.deinit();
    try std.testing.expectEqual(@as(usize, 2), method_locations.value.array.items.len);
    try std.testing.expect(std.mem.indexOf(u8, method_json, "\"line\":11") != null);
    try std.testing.expect(std.mem.indexOf(u8, method_json, "\"line\":14") != null);

    const protocol_position = positionAt(text, "protocol Shape", "protocol ".len);
    const protocol_json = try implementation.implementationsJson(
        std.testing.allocator,
        snapshot,
        path,
        protocol_position.line,
        protocol_position.character,
    );
    defer std.testing.allocator.free(protocol_json);
    const protocol_locations = try parseLocations(protocol_json);
    defer protocol_locations.deinit();
    try std.testing.expectEqual(@as(usize, 2), protocol_locations.value.array.items.len);
    try std.testing.expect(std.mem.indexOf(u8, protocol_json, "\"line\":10") != null);
    try std.testing.expect(std.mem.indexOf(u8, protocol_json, "\"line\":13") != null);
}

test "lsp implementation follows protocol declarations across modules" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const util_text =
        \\pub protocol Shape {
        \\    fn area(self: &const Self): i32;
        \\}
        \\
    ;
    const main_text =
        \\import .util;
        \\struct Square {
        \\    side: i32;
        \\}
        \\impl Square: util.Shape {
        \\    fn area(self: &const Square): i32 { return self.side * self.side; }
        \\}
        \\fn main(): i32 { return 0; }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "util.cy", .data = util_text });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = main_text });
    const util_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "util.cy");
    defer std.testing.allocator.free(util_path);
    const main_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(main_path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/implementation-cross/main.cy";
    _ = try session.putDocument(uri, 1, main_text);
    const snapshot = (try session.semanticDocument(uri, main_path, true)).?;
    const method_position = positionAt(util_text, "fn area", "fn ".len);
    const json = try implementation.implementationsJson(
        std.testing.allocator,
        snapshot,
        util_path,
        method_position.line,
        method_position.character,
    );
    defer std.testing.allocator.free(json);
    const locations = try parseLocations(json);
    defer locations.deinit();
    try std.testing.expectEqual(@as(usize, 1), locations.value.array.items.len);
    try std.testing.expect(std.mem.endsWith(
        u8,
        locations.value.array.items[0].object.get("uri").?.string,
        "main.cy",
    ));
}

fn parseLocations(json: []const u8) !std.json.Parsed(std.json.Value) {
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    try std.testing.expect(parsed.value == .array);
    return parsed;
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
