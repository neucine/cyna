const std = @import("std");
const lexer = @import("../compiler/lexer/lexer.zig");

pub fn rangesJson(allocator: std.mem.Allocator, text: []const u8) ![]u8 {
    const tokens = lexer.lexAll(allocator, text) catch return try allocator.dupe(u8, "[]");
    defer allocator.free(tokens);

    var stack: std.ArrayListUnmanaged(usize) = .empty;
    defer stack.deinit(allocator);
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    var needs_comma = false;

    for (tokens, 0..) |token, index| {
        switch (token.tag) {
            .l_brace => try stack.append(allocator, index),
            .r_brace => {
                const open_index = stack.pop() orelse continue;
                const open = tokens[open_index];
                if (open.line == token.line) continue;
                if (needs_comma) try out.append(allocator, ',');
                needs_comma = true;
                try out.print(
                    allocator,
                    "{{\"startLine\":{},\"startCharacter\":{},\"endLine\":{},\"endCharacter\":{}}}",
                    .{
                        if (open.line > 0) open.line - 1 else 0,
                        if (open.column > 0) open.column - 1 else 0,
                        if (token.line > 0) token.line - 1 else 0,
                        if (token.end_column > 0) token.end_column - 1 else 0,
                    },
                );
            },
            else => {},
        }
    }

    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}
