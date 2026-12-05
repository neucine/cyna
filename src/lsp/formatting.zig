const std = @import("std");
const diagnostics = @import("../compiler/diagnostics.zig");
const formatter = @import("../formatter.zig");

pub fn editsJson(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
) ![]u8 {
    var diagnostic_context = diagnostics.Context.discarded();
    const formatted = formatter.format(allocator, path, text, &diagnostic_context) catch {
        return try allocator.dupe(u8, "null");
    };
    defer allocator.free(formatted);
    if (std.mem.eql(u8, formatted, text)) return try allocator.dupe(u8, "[]");

    const end = documentEnd(text);
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "[{\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":");
    try out.print(allocator, "{},\"character\":{}", .{ end.line, end.character });
    try out.appendSlice(allocator, "}},\"newText\":");
    try out.print(allocator, "{f}", .{std.json.fmt(formatted, .{})});
    try out.appendSlice(allocator, "}]");
    return try out.toOwnedSlice(allocator);
}

const Position = struct {
    line: usize,
    character: usize,
};

fn documentEnd(text: []const u8) Position {
    var line: usize = 0;
    var last_start: usize = 0;
    for (text, 0..) |byte, index| {
        if (byte == '\n') {
            line += 1;
            last_start = index + 1;
        }
    }
    var last_len = text.len - last_start;
    if (last_len > 0 and text[text.len - 1] == '\n') {
        last_len = 0;
        last_start = text.len;
    }
    return .{ .line = line, .character = utf16Length(text[last_start .. last_start + last_len]) };
}

fn utf16Length(bytes: []const u8) usize {
    var length: usize = 0;
    var index: usize = 0;
    while (index < bytes.len) {
        const sequence_length = std.unicode.utf8ByteSequenceLength(bytes[index]) catch {
            index += 1;
            length += 1;
            continue;
        };
        if (index + sequence_length > bytes.len) {
            index += 1;
            length += 1;
            continue;
        }
        const codepoint = std.unicode.utf8Decode(bytes[index .. index + sequence_length]) catch {
            index += 1;
            length += 1;
            continue;
        };
        length += if (codepoint > 0xFFFF) 2 else 1;
        index += sequence_length;
    }
    return length;
}
