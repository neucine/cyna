const std = @import("std");
const compat = @import("cyna").compat;
const semantic_tokens = @import("cyna").lsp.semantic_tokens;
const session_mod = @import("cyna").lsp.session;

const DecodedToken = struct {
    line: usize,
    start: usize,
    length: usize,
    token_type: u64,
    modifiers: u64,
};

test "lsp semantic tokens classify declarations, members, parameters, and literals" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\struct User {
        \\    name: string;
        \\    fn greet(self: &const User): string { return self.name; }
        \\}
        \\enum Color { red, blue }
        \\const Answer = 42;
        \\fn helper(value: i32): i32 {
        \\    const local = value + Answer;
        \\    const message = "hello";
        \\    return local;
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/semantic-tokens/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const parsed = (try session.parsedDocument(uri, path)).?;
    const snapshot = (try session.semanticDocument(uri, path, true)).?;

    const json = try semantic_tokens.json(std.testing.allocator, text, parsed.program, snapshot);
    defer std.testing.allocator.free(json);
    const value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer value.deinit();

    const tokens = try decodeTokens(std.testing.allocator, value.value.object.get("data").?.array);
    defer std.testing.allocator.free(tokens);

    try expectToken(text, tokens, "User", 0, 2, 1);
    try expectToken(text, tokens, "name", 0, 8, 1);
    try expectToken(text, tokens, "greet", 0, 11, 1);
    try expectToken(text, tokens, "self", 0, 6, 1);
    try expectToken(text, tokens, "red", 0, 9, 1);
    try expectToken(text, tokens, "Answer", 0, 7, 3);
    try expectToken(text, tokens, "value", 0, 6, 1);
    try expectToken(text, tokens, "local", 0, 7, 3);
    try expectToken(text, tokens, "fn", 0, 12, 0);
    try expectToken(text, tokens, "42", 0, 14, 0);
    try expectToken(text, tokens, "\"hello\"", 0, 13, 0);

    try expectToken(text, tokens, "name", 1, 8, 0);
    try expectToken(text, tokens, "Answer", 1, 7, 2);
}

fn decodeTokens(allocator: std.mem.Allocator, data: std.json.Array) ![]DecodedToken {
    var tokens: std.ArrayListUnmanaged(DecodedToken) = .empty;
    errdefer tokens.deinit(allocator);
    var line: usize = 0;
    var start: usize = 0;
    var index: usize = 0;
    while (index + 4 < data.items.len) : (index += 5) {
        const delta_line: usize = @intCast(data.items[index].integer);
        const delta_start: usize = @intCast(data.items[index + 1].integer);
        line += delta_line;
        start = if (delta_line == 0) start + delta_start else delta_start;
        try tokens.append(allocator, .{
            .line = line,
            .start = start,
            .length = @intCast(data.items[index + 2].integer),
            .token_type = @intCast(data.items[index + 3].integer),
            .modifiers = @intCast(data.items[index + 4].integer),
        });
    }
    return tokens.toOwnedSlice(allocator);
}

fn expectToken(
    text: []const u8,
    tokens: []const DecodedToken,
    needle: []const u8,
    occurrence: usize,
    expected_type: u64,
    expected_declaration_or_readonly: u64,
) !void {
    const position = positionOfOccurrence(text, needle, occurrence);
    for (tokens) |token| {
        if (token.line != position.line or token.start != position.character) continue;
        try std.testing.expectEqual(expected_type, token.token_type);
        try std.testing.expectEqual(expected_declaration_or_readonly, token.modifiers & 3);
        try std.testing.expect(token.length > 0);
        return;
    }
    std.debug.print("missing semantic token for {s} at {d}:{d}\n", .{ needle, position.line, position.character });
    return error.TestExpectedEqual;
}

fn positionOfOccurrence(text: []const u8, needle: []const u8, occurrence: usize) struct { line: usize, character: usize } {
    var index: usize = 0;
    var current: usize = 0;
    while (current <= occurrence) : (current += 1) {
        const found = std.mem.indexOfPos(u8, text, index, needle) orelse return .{ .line = 0, .character = 0 };
        index = found + needle.len;
        if (current == occurrence) {
            var line: usize = 0;
            var line_start: usize = 0;
            for (text[0..found], 0..) |byte, offset| {
                if (byte == '\n') {
                    line += 1;
                    line_start = offset + 1;
                }
            }
            return .{ .line = line, .character = found - line_start };
        }
    }
    return .{ .line = 0, .character = 0 };
}
