const std = @import("std");
const analysis = @import("analysis.zig");
const presentation = @import("presentation.zig");
const ast = @import("../compiler/parser/ast.zig");
const loader = @import("../compiler/loader.zig");
const lexer = @import("../compiler/lexer/lexer.zig");

pub fn fromSemanticSnapshotJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
) ![]u8 {
    const loaded = snapshot.loaded orelse return try allocator.dupe(u8, "[]");
    const current_module = snapshot.current_module_name orelse loaded.root_module_name;
    const info = findModuleInfo(loaded.program, current_module) orelse return try allocator.dupe(u8, "[]");
    const source = for (loaded.module_names, loaded.sources) |name, text| {
        if (std.mem.eql(u8, name, current_module)) break text;
    } else return try allocator.dupe(u8, "[]");
    const tokens = for (loaded.module_names, loaded.tokens) |name, module_tokens| {
        if (std.mem.eql(u8, name, current_module)) break module_tokens;
    } else return try allocator.dupe(u8, "[]");

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    var needs_comma = false;
    for (info.imports) |decl| {
        const source_path = sourcePathForModule(loaded, decl.path) orelse continue;
        const range = importPathRange(source, tokens, decl) orelse continue;
        const target = try presentation.pathToUriAlloc(allocator, source_path);
        defer allocator.free(target);
        if (needs_comma) try out.append(allocator, ',');
        needs_comma = true;
        try out.appendSlice(allocator, "{\"range\":{\"start\":{\"line\":");
        try out.print(allocator, "{},\"character\":{}}},\"end\":{{\"line\":", .{ range.start.line, range.start.character });
        try out.print(allocator, "{},\"character\":{}", .{ range.end.line, range.end.character });
        try out.appendSlice(allocator, "}},\"target\":");
        try out.print(allocator, "{f}", .{std.json.fmt(target, .{})});
        try out.append(allocator, '}');
    }
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}

fn importPathRange(source: []const u8, tokens: []const lexer.Token, decl: ast.ImportDecl) ?presentation.Range {
    var segment_count: usize = 1;
    for (decl.path) |byte| if (byte == '.') {
        segment_count += 1;
    };
    var first: ?usize = null;
    var last: ?usize = null;
    var segments_seen: usize = 0;
    for (tokens) |token| {
        if (token.offset < decl.path_token.offset) continue;
        if (first == null) first = token.offset;
        if (token.tag == .dot) continue;
        if (segments_seen > 0 and token.offset > (last orelse 0) and token.tag != .identifier and token.tag != .keyword_alloc) break;
        segments_seen += 1;
        last = token.end_offset;
        if (segments_seen == segment_count) break;
    }
    if (segments_seen != segment_count) return null;
    const start = presentation.positionAt(source, first orelse return null) orelse return null;
    const end = presentation.positionAt(source, last orelse return null) orelse return null;
    return .{ .start = start, .end = end };
}

fn findModuleInfo(program: ast.Program, module_name: []const u8) ?ast.ModuleInfo {
    for (program.module_infos) |info| {
        if (std.mem.eql(u8, info.name, module_name)) return info;
    }
    return null;
}

fn sourcePathForModule(loaded: loader.LoadedProgram, module_name: []const u8) ?[]const u8 {
    for (loaded.module_names, loaded.source_paths) |name, source_path| {
        if (std.mem.eql(u8, name, module_name)) return source_path;
    }
    return null;
}
