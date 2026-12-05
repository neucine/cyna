const std = @import("std");
const analysis = @import("analysis.zig");
const presentation = @import("presentation.zig");
const ast = @import("../compiler/parser/ast.zig");
const loader = @import("../compiler/loader.zig");

pub fn fromSemanticSnapshotJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
) ![]u8 {
    const loaded = snapshot.loaded orelse return try allocator.dupe(u8, "[]");
    const current_module = snapshot.current_module_name orelse loaded.root_module_name;
    const info = findModuleInfo(loaded.program, current_module) orelse return try allocator.dupe(u8, "[]");

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    var needs_comma = false;
    for (info.imports) |decl| {
        const source_path = sourcePathForModule(loaded, decl.path) orelse continue;
        const target = try presentation.pathToUriAlloc(allocator, source_path);
        defer allocator.free(target);
        if (needs_comma) try out.append(allocator, ',');
        needs_comma = true;
        try out.appendSlice(allocator, "{\"range\":{\"start\":{\"line\":");
        try out.print(allocator, "{},\"character\":{}}},\"end\":{{\"line\":", .{
            if (decl.path_token.line > 0) decl.path_token.line - 1 else 0,
            if (decl.path_token.column > 0) decl.path_token.column - 1 else 0,
        });
        try out.print(allocator, "{},\"character\":{}", .{
            if (decl.path_token.line > 0) decl.path_token.line - 1 else 0,
            if (decl.path_token.end_column > 0) decl.path_token.end_column - 1 else 1,
        });
        try out.appendSlice(allocator, "}},\"target\":");
        try out.print(allocator, "{f}", .{std.json.fmt(target, .{})});
        try out.append(allocator, '}');
    }
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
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
