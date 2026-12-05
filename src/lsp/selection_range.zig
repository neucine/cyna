const std = @import("std");
const lexer = @import("../compiler/lexer/lexer.zig");
const presentation = @import("presentation.zig");

const Span = struct {
    start: usize,
    end: usize,
};

pub fn rangesJson(
    allocator: std.mem.Allocator,
    text: []const u8,
    positions: []const presentation.Position,
) ![]u8 {
    const tokens = lexer.lexAll(allocator, text) catch return try allocator.dupe(u8, "[]");
    defer allocator.free(tokens);

    const pairs = try allocator.alloc(?usize, tokens.len);
    defer allocator.free(pairs);
    @memset(pairs, null);
    try matchDelimiters(allocator, tokens, pairs);

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    for (positions, 0..) |position, index| {
        if (index != 0) try out.append(allocator, ',');
        const offset = offsetAt(text, position) orelse {
            try out.appendSlice(allocator, "null");
            continue;
        };
        var spans: std.ArrayListUnmanaged(Span) = .empty;
        defer spans.deinit(allocator);
        try collectSpans(allocator, text, tokens, pairs, offset, &spans);
        try appendSelectionJson(allocator, &out, text, spans.items);
    }
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}

fn matchDelimiters(
    allocator: std.mem.Allocator,
    tokens: []const lexer.Token,
    pairs: []?usize,
) !void {
    var stack: std.ArrayListUnmanaged(usize) = .empty;
    defer stack.deinit(allocator);

    for (tokens, 0..) |token, index| {
        switch (token.tag) {
            .l_paren, .l_brace, .l_bracket => try stack.append(allocator, index),
            .r_paren, .r_brace, .r_bracket => {
                var match_depth: ?usize = null;
                var depth = stack.items.len;
                while (depth > 0) {
                    depth -= 1;
                    if (matchingDelimiter(tokens[stack.items[depth]].tag, token.tag)) {
                        match_depth = depth;
                        break;
                    }
                }
                const open_depth = match_depth orelse continue;
                const open_index = stack.items[open_depth];
                stack.items.len = open_depth;
                pairs[open_index] = index;
                pairs[index] = open_index;
            },
            else => {},
        }
    }
}

fn collectSpans(
    allocator: std.mem.Allocator,
    text: []const u8,
    tokens: []const lexer.Token,
    pairs: []const ?usize,
    offset: usize,
    spans: *std.ArrayListUnmanaged(Span),
) !void {
    var found_token = false;
    for (tokens, 0..) |token, index| {
        if (token.tag == .eof or token.offset == token.end_offset) continue;
        if (offset < token.offset or offset >= token.end_offset) continue;
        found_token = true;
        try appendSpan(allocator, spans, .{ .start = token.offset, .end = token.end_offset });
        if (isOpeningDelimiter(token.tag)) {
            if (pairs[index]) |close_index| {
                const close = tokens[close_index];
                try appendSpan(allocator, spans, .{ .start = token.offset, .end = close.end_offset });
            }
        } else if (isClosingDelimiter(token.tag)) {
            if (pairs[index]) |open_index| {
                const open = tokens[open_index];
                try appendSpan(allocator, spans, .{ .start = open.offset, .end = token.end_offset });
            }
        }
    }

    if (!found_token) {
        for (tokens) |token| {
            if (token.tag == .eof or token.offset == token.end_offset) continue;
            if (token.end_offset != offset) continue;
            try appendSpan(allocator, spans, .{ .start = token.offset, .end = token.end_offset });
        }
    }

    for (tokens, 0..) |token, index| {
        if (!isOpeningDelimiter(token.tag) or token.offset > offset) continue;
        const close_index = pairs[index] orelse {
            const start = if (index > 0 and tokens[index - 1].end_offset == token.offset and
                (tokens[index - 1].tag == .identifier or tokens[index - 1].tag == .r_paren or tokens[index - 1].tag == .r_bracket))
                tokens[index - 1].offset
            else
                token.offset;
            const end = lineEndAt(text, token.offset);
            if (end < offset) continue;
            try appendSpan(allocator, spans, .{
                .start = start,
                .end = end,
            });
            continue;
        };
        const close = tokens[close_index];
        if (close.end_offset < offset) continue;
        try appendSpan(allocator, spans, .{ .start = token.offset, .end = close.end_offset });
    }

    for (tokens, 0..) |token, index| {
        if (!isOpeningDelimiter(token.tag) or token.offset <= offset) continue;
        if (index == 0 or token.offset != tokens[index - 1].end_offset) continue;
        const previous = tokens[index - 1];
        if (previous.tag != .identifier or offset < previous.offset or offset > previous.end_offset) continue;
        const close_index = pairs[index] orelse continue;
        const close = tokens[close_index];
        try appendSpan(allocator, spans, .{ .start = previous.offset, .end = close.end_offset });
    }

    const line_start = lineStartAt(text, offset);
    const line_end = lineEndAt(text, offset);
    try appendSpan(allocator, spans, .{ .start = line_start, .end = line_end });
    try appendSpan(allocator, spans, .{ .start = 0, .end = text.len });

    std.mem.sort(Span, spans.items, {}, spanLessThan);
}

fn appendSpan(allocator: std.mem.Allocator, spans: *std.ArrayListUnmanaged(Span), candidate: Span) !void {
    if (candidate.start > candidate.end) return;
    for (spans.items) |span| {
        if (span.start == candidate.start and span.end == candidate.end) return;
    }
    try spans.append(allocator, candidate);
}

fn spanLessThan(_: void, a: Span, b: Span) bool {
    const a_len = a.end - a.start;
    const b_len = b.end - b.start;
    if (a_len != b_len) return a_len < b_len;
    if (a.start != b.start) return a.start < b.start;
    return a.end < b.end;
}

fn appendSelectionJson(
    allocator: std.mem.Allocator,
    out: *std.ArrayListUnmanaged(u8),
    text: []const u8,
    spans: []const Span,
) !void {
    if (spans.len == 0) {
        try out.appendSlice(allocator, "null");
        return;
    }
    for (spans, 0..) |span, index| {
        const start = presentation.positionAt(text, span.start) orelse {
            try out.appendSlice(allocator, "null");
            return;
        };
        const end = presentation.positionAt(text, span.end) orelse {
            try out.appendSlice(allocator, "null");
            return;
        };
        try out.print(
            allocator,
            "{{\"range\":{{\"start\":{{\"line\":{},\"character\":{}}},\"end\":{{\"line\":{},\"character\":{}}}}}",
            .{ start.line, start.character, end.line, end.character },
        );
        if (index + 1 < spans.len) try out.appendSlice(allocator, ",\"parent\":");
    }
    for (spans) |_| try out.append(allocator, '}');
}

fn matchingDelimiter(open: lexer.TokenTag, close: lexer.TokenTag) bool {
    return (open == .l_paren and close == .r_paren) or
        (open == .l_brace and close == .r_brace) or
        (open == .l_bracket and close == .r_bracket);
}

fn isOpeningDelimiter(tag: lexer.TokenTag) bool {
    return tag == .l_paren or tag == .l_brace or tag == .l_bracket;
}

fn isClosingDelimiter(tag: lexer.TokenTag) bool {
    return tag == .r_paren or tag == .r_brace or tag == .r_bracket;
}

fn lineStartAt(text: []const u8, offset: usize) usize {
    const clamped = @min(offset, text.len);
    const newline = std.mem.lastIndexOfScalar(u8, text[0..clamped], '\n') orelse return 0;
    return newline + 1;
}

fn lineEndAt(text: []const u8, offset: usize) usize {
    const clamped = @min(offset, text.len);
    return std.mem.indexOfScalarPos(u8, text, clamped, '\n') orelse text.len;
}

fn offsetAt(text: []const u8, position: presentation.Position) ?usize {
    var line: usize = 0;
    var character: usize = 0;
    var index: usize = 0;
    while (index < text.len) {
        if (line == position.line and character == position.character) return index;
        const length = std.unicode.utf8ByteSequenceLength(text[index]) catch return null;
        if (index + length > text.len) return null;
        const codepoint = std.unicode.utf8Decode(text[index .. index + length]) catch return null;
        if (codepoint == '\n') {
            if (line == position.line) return index;
            line += 1;
            character = 0;
        } else {
            character += if (codepoint > 0xffff) 2 else 1;
        }
        index += length;
    }
    if (line == position.line and character == position.character) return index;
    return null;
}
