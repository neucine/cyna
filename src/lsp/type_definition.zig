const std = @import("std");
const analysis = @import("analysis.zig");
const ast = @import("../compiler/parser/ast.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const sema = @import("../compiler/sema/sema.zig");
const session_mod = @import("../compiler/sema/session.zig");
const presentation = @import("presentation.zig");

pub fn typeDefinitionJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    line: usize,
    character: usize,
) ![]u8 {
    const loaded = snapshot.loaded orelse return try allocator.dupe(u8, "null");

    if (hoverFactAt(snapshot.hover_facts, line, character)) |fact| {
        if (fact.type_declaration) |declaration| {
            if (try declarationJson(allocator, snapshot, loaded.program, declaration)) |json| return json;
        }
    }

    const module_name = snapshot.current_module_name orelse loaded.root_module_name;
    if (symbolFactAt(snapshot.symbol_facts, module_name, line, character)) |fact| {
        switch (fact.symbol) {
            .declaration => |declaration| {
                if (try declarationJson(allocator, snapshot, loaded.program, declaration)) |json| return json;
            },
            else => {},
        }
    }
    return try allocator.dupe(u8, "null");
}

fn declarationJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    program: ast.Program,
    declaration: session_mod.DeclarationSymbol,
) !?[]u8 {
    const token = findTypeDeclarationToken(program, declaration) orelse return null;
    const path = pathForModule(snapshot, declaration.module_name) orelse return null;
    const uri = try presentation.pathToUriAlloc(allocator, path);
    defer allocator.free(uri);

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"uri\":");
    try out.print(allocator, "{f}", .{std.json.fmt(uri, .{})});
    try out.appendSlice(allocator, ",\"range\":");
    try appendTokenRangeJson(&out, allocator, snapshot, path, token);
    try out.append(allocator, '}');
    return try out.toOwnedSlice(allocator);
}

fn findTypeDeclarationToken(program: ast.Program, declaration: session_mod.DeclarationSymbol) ?lexer.Token {
    for (program.aliases) |decl| {
        if (matchesDeclaration(decl.module_name, null, decl.name, declaration)) return decl.name_token;
    }
    for (program.enums) |decl| {
        if (matchesDeclaration(decl.module_name, null, decl.name, declaration)) return decl.name_token;
    }
    for (program.unions) |decl| {
        if (matchesDeclaration(decl.module_name, null, decl.name, declaration)) return decl.name_token;
    }
    for (program.protocols) |decl| {
        if (matchesDeclaration(decl.module_name, null, decl.name, declaration)) return decl.name_token;
    }
    for (program.structs) |decl| {
        if (matchesDeclaration(decl.module_name, null, decl.name, declaration)) return decl.name_token;
    }
    return null;
}

fn matchesDeclaration(
    module_name: []const u8,
    owner: ?[]const u8,
    name: []const u8,
    declaration: session_mod.DeclarationSymbol,
) bool {
    if (!std.mem.eql(u8, module_name, declaration.module_name)) return false;
    if (!std.mem.eql(u8, name, declaration.name)) return false;
    if (owner == null or declaration.owner == null) return owner == null and declaration.owner == null;
    return std.mem.eql(u8, owner.?, declaration.owner.?);
}

fn hoverFactAt(
    facts: []const sema.SemanticHoverFact,
    line: usize,
    character: usize,
) ?sema.SemanticHoverFact {
    for (facts) |fact| {
        if (fact.line == line and character >= fact.start and character <= fact.end) return fact;
    }
    return null;
}

fn symbolFactAt(
    facts: []const sema.SemanticSymbolFact,
    module_name: []const u8,
    line: usize,
    character: usize,
) ?sema.SemanticSymbolFact {
    var selected: ?sema.SemanticSymbolFact = null;
    for (facts) |fact| {
        if (!std.mem.eql(u8, fact.module_name, module_name)) continue;
        if (fact.line != line or character < fact.start or character > fact.end) continue;
        if (selected == null or (!fact.is_declaration and selected.?.is_declaration)) selected = fact;
    }
    return selected;
}

fn appendTokenRangeJson(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    path: []const u8,
    token: lexer.Token,
) !void {
    const source = snapshot.sources.sourceForPath(path);
    const start = if (source) |value| presentation.positionAt(value.text, token.offset) else null;
    const end = if (source) |value| presentation.positionAt(value.text, token.end_offset) else null;
    try out.print(
        allocator,
        "{{\"start\":{{\"line\":{},\"character\":{}}},\"end\":{{\"line\":{},\"character\":{}}}}}",
        .{
            if (start) |position| position.line else if (token.line > 0) token.line - 1 else 0,
            if (start) |position| position.character else if (token.column > 0) token.column - 1 else 0,
            if (end) |position| position.line else if (token.line > 0) token.line - 1 else 0,
            if (end) |position| position.character else token.end_column,
        },
    );
}

fn pathForModule(snapshot: *const analysis.Snapshot, module_name: []const u8) ?[]const u8 {
    if (snapshot.loaded) |loaded| {
        for (loaded.module_names, loaded.source_paths) |name, path| {
            if (std.mem.eql(u8, name, module_name)) return path;
        }
    }
    return null;
}
