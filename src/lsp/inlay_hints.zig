const std = @import("std");
const ast = @import("../compiler/parser/ast.zig");
const sema = @import("../compiler/sema/sema.zig");

const HintRange = struct {
    start_line: usize,
    end_line: usize,
};

pub fn hintsJson(
    allocator: std.mem.Allocator,
    program: ast.Program,
    facts: []const sema.SemanticHoverFact,
    range: HintRange,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    var needs_comma = false;
    for (program.functions) |function| {
        for (function.body) |stmt| {
            try appendStmtHints(allocator, &out, &needs_comma, stmt, facts, range);
        }
    }
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}

fn appendStmtHints(
    allocator: std.mem.Allocator,
    out: *std.ArrayListUnmanaged(u8),
    needs_comma: *bool,
    stmt: ast.Stmt,
    facts: []const sema.SemanticHoverFact,
    range: HintRange,
) !void {
    switch (stmt) {
        .local => |local| {
            if (local.type_name != null) return;
            const line = if (local.name_token.line > 0) local.name_token.line - 1 else 0;
            if (line < range.start_line or line > range.end_line) return;
            const start = if (local.name_token.column > 0) local.name_token.column - 1 else 0;
            const spelling = factTypeAt(facts, line, start) orelse return;
            const label = try std.fmt.allocPrint(allocator, ": {s}", .{spelling});
            defer allocator.free(label);
            if (needs_comma.*) try out.append(allocator, ',');
            needs_comma.* = true;
            try out.appendSlice(allocator, "{\"position\":{\"line\":");
            try out.print(allocator, "{},\"character\":{}}},\"label\":", .{
                line,
                if (local.name_token.end_column > 0) local.name_token.end_column - 1 else start + 1,
            });
            try out.print(allocator, "{f}", .{std.json.fmt(label, .{})});
            try out.appendSlice(allocator, ",\"kind\":1}");
        },
        .unchecked => |body| {
            for (body) |child| try appendStmtHints(allocator, out, needs_comma, child, facts, range);
        },
        .@"if" => |if_stmt| {
            for (if_stmt.then_body) |child| try appendStmtHints(allocator, out, needs_comma, child, facts, range);
            for (if_stmt.else_body) |child| try appendStmtHints(allocator, out, needs_comma, child, facts, range);
        },
        .@"while" => |while_stmt| {
            for (while_stmt.body) |child| try appendStmtHints(allocator, out, needs_comma, child, facts, range);
        },
        .@"for" => |for_stmt| {
            for (for_stmt.body) |child| try appendStmtHints(allocator, out, needs_comma, child, facts, range);
        },
        .@"switch" => |switch_stmt| {
            for (switch_stmt.cases) |case| {
                for (case.body) |child| try appendStmtHints(allocator, out, needs_comma, child, facts, range);
            }
            for (switch_stmt.else_body) |child| try appendStmtHints(allocator, out, needs_comma, child, facts, range);
        },
        .using_alloc => |using_alloc| {
            for (using_alloc.body) |child| try appendStmtHints(allocator, out, needs_comma, child, facts, range);
        },
        else => {},
    }
}

fn factTypeAt(facts: []const sema.SemanticHoverFact, line: usize, start: usize) ?[]const u8 {
    for (facts) |fact| {
        if (fact.line != line or fact.start != start) continue;
        return typeFromMarkdown(fact.markdown);
    }
    return null;
}

fn typeFromMarkdown(markdown: []const u8) ?[]const u8 {
    const header = "```cyna\n";
    if (!std.mem.startsWith(u8, markdown, header)) return null;
    const content_start = header.len;
    const content_end = std.mem.indexOfPos(u8, markdown, content_start, "\n") orelse return null;
    const line = markdown[content_start..content_end];
    const colon = std.mem.indexOfScalar(u8, line, ':') orelse return null;
    return std.mem.trim(u8, line[colon + 1 ..], " \t");
}
