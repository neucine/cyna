const std = @import("std");

pub const Span = struct {
    offset: usize,
    end: usize,

    pub fn raw(self: Span, source: []const u8) []const u8 {
        return source[self.offset..self.end];
    }
};

pub const DocError = error{ InvalidDocComment, OutOfMemory };

/// Find the contiguous `///` block immediately before a declaration token.
///
/// The declaration token must begin a line, apart from indentation. A blank
/// line or a non-doc comment between the block and the declaration breaks
/// attachment.
pub fn outerSpan(source: []const u8, declaration_offset: usize) ?Span {
    if (declaration_offset > source.len) return null;

    const declaration_line_start = lineStart(source, declaration_offset);
    if (!isIndentation(source[declaration_line_start..declaration_offset])) return null;

    var block_start = declaration_line_start;
    var block_end = declaration_line_start;
    var found = false;

    while (block_start > 0) {
        const newline = block_start - 1;
        if (source[newline] != '\n') break;

        const previous_start = lineStart(source, newline);
        const previous_end = previous_start + trimLineEnd(source[previous_start..newline]);
        if (!isDocLine(source[previous_start..previous_end], "///")) break;

        if (!found) block_end = previous_end;
        found = true;
        block_start = previous_start;
    }

    if (!found) return null;
    return .{ .offset = block_start, .end = block_end };
}

/// Find the first contiguous `//!` block before the first source token.
pub fn moduleSpan(source: []const u8, first_token_offset: usize) ?Span {
    const limit = @min(first_token_offset, source.len);
    var line_start: usize = 0;

    while (line_start < limit) {
        const line_end = std.mem.indexOfScalarPos(u8, source, line_start, '\n') orelse limit;
        const content_end = line_start + trimLineEnd(source[line_start..@min(line_end, limit)]);
        if (isDocLine(source[line_start..content_end], "//!")) {
            const block_start = line_start;
            var block_end = content_end;

            while (block_end < limit) {
                if (source[block_end] != '\n') break;
                const next_start = block_end + 1;
                const next_end = std.mem.indexOfScalarPos(u8, source, next_start, '\n') orelse limit;
                const next_content_end = next_start + trimLineEnd(source[next_start..@min(next_end, limit)]);
                if (!isDocLine(source[next_start..next_content_end], "//!")) break;
                block_end = next_content_end;
            }

            return .{ .offset = block_start, .end = block_end };
        }

        if (line_end >= limit) break;
        line_start = line_end + 1;
    }

    return null;
}

/// Render a doc-comment block at or below its declaration indent.
pub fn render(allocator: std.mem.Allocator, source: []const u8, span: Span) DocError![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);

    var lines = std.mem.splitScalar(u8, span.raw(source), '\n');
    var first = true;
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, "\r");
        const trimmed = std.mem.trimStart(u8, line, " \t");
        const marker = if (std.mem.startsWith(u8, trimmed, "///")) "///" else if (std.mem.startsWith(u8, trimmed, "//!")) "//!" else return DocError.InvalidDocComment;
        if (trimmed.len > marker.len and trimmed[marker.len] != ' ' and trimmed[marker.len] != '\t') return DocError.InvalidDocComment;

        var content = trimmed[marker.len..];
        if (content.len > 0 and (content[0] == ' ' or content[0] == '\t')) content = content[1..];

        if (!first) try out.append(allocator, '\n');
        try out.appendSlice(allocator, content);
        first = false;
    }

    return out.toOwnedSlice(allocator);
}

fn lineStart(source: []const u8, offset: usize) usize {
    if (offset == 0) return 0;
    return if (std.mem.lastIndexOfScalar(u8, source[0..offset], '\n')) |newline| newline + 1 else 0;
}

fn trimLineEnd(line: []const u8) usize {
    var end = line.len;
    while (end > 0 and (line[end - 1] == ' ' or line[end - 1] == '\t' or line[end - 1] == '\r')) end -= 1;
    return end;
}

fn isIndentation(bytes: []const u8) bool {
    for (bytes) |byte| {
        if (byte != ' ' and byte != '\t') return false;
    }
    return true;
}

fn isDocLine(line: []const u8, marker: []const u8) bool {
    const trimmed = std.mem.trimStart(u8, line, " \t");
    if (!std.mem.startsWith(u8, trimmed, marker)) return false;
    if (trimmed.len == marker.len) return true;
    return trimmed[marker.len] == ' ' or trimmed[marker.len] == '\t';
}

test "outer docs attach only across whitespace" {
    const source =
        \\/// First line.
        \\/// Second line.
        \\pub fn run(): void {}
    ;
    const span = outerSpan(source, std.mem.indexOf(u8, source, "pub").?).?;
    const rendered = try render(std.testing.allocator, source, span);
    defer std.testing.allocator.free(rendered);
    try std.testing.expectEqualStrings("First line.\nSecond line.", rendered);
}

test "outer docs require a direct declaration line" {
    const source =
        \\/// Detached.
        \\
        \\pub fn run(): void {}
    ;
    const source_comment =
        \\/// Broken by a plain comment.
        \\// implementation note
        \\pub fn run(): void {}
    ;
    try std.testing.expect(outerSpan(source, std.mem.indexOf(u8, source, "pub").?) == null);
    try std.testing.expect(outerSpan(source_comment, std.mem.indexOf(u8, source_comment, "pub").?) == null);
}

test "outer docs reject four-slash comments" {
    const source =
        \\//// Not documentation.
        \\fn run(): void {}
    ;
    try std.testing.expect(outerSpan(source, std.mem.indexOf(u8, source, "fn").?) == null);
}

test "module docs attach before the first token" {
    const source =
        \\// Copyright.
        \\
        \\//! Module summary.
        \\//!
        \\//! More detail.
        \\
        \\import std.io;
        \\fn main(): i32 { return 0; }
    ;
    const span = moduleSpan(source, std.mem.indexOf(u8, source, "import").?).?;
    const rendered = try render(std.testing.allocator, source, span);
    defer std.testing.allocator.free(rendered);
    try std.testing.expectEqualStrings("Module summary.\n\nMore detail.", rendered);
}

test "module docs do not attach after source starts" {
    const source =
        \\fn main(): i32 { return 0; }
        \\//! Too late.
    ;
    try std.testing.expect(moduleSpan(source, std.mem.indexOf(u8, source, "fn").?) == null);
}
