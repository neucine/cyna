const std = @import("std");
const analysis = @import("analysis.zig");
const ast = @import("../compiler/parser/ast.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const presentation = @import("presentation.zig");
const sema = @import("../compiler/sema/sema.zig");

const Position = struct {
    line: usize,
    start_offset: usize,
    end_offset: usize,
};

const Location = struct {
    path: []const u8,
    position: Position,
};

pub fn implementationsJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    path: []const u8,
    line: usize,
    character: usize,
) ![]u8 {
    const loaded = snapshot.loaded orelse return try allocator.dupe(u8, "[]");
    const module_name = moduleForPath(snapshot, path) orelse "";
    const symbol = symbolAt(snapshot, module_name, line, character) orelse return try allocator.dupe(u8, "[]");
    const declaration = switch (symbol) {
        .declaration => |decl| decl,
        else => return try allocator.dupe(u8, "[]"),
    };

    var locations: std.ArrayListUnmanaged(Location) = .empty;
    defer locations.deinit(allocator);

    if (declaration.owner) |owner| {
        if (findProtocol(loaded.program, declaration.module_name, owner)) |protocol| {
            try collectMethodImplementations(allocator, snapshot, loaded.program, protocol, declaration.name, &locations);
        }
    } else if (findProtocol(loaded.program, declaration.module_name, declaration.name)) |protocol| {
        try collectProtocolImplementations(allocator, snapshot, loaded.program, protocol, &locations);
    }

    return try locationsJson(allocator, snapshot, locations.items);
}

fn collectMethodImplementations(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    program: ast.Program,
    protocol: ast.ProtocolDecl,
    method_name: []const u8,
    locations: *std.ArrayListUnmanaged(Location),
) !void {
    for (program.impls) |impl_decl| {
        if (!typeRefersTo(impl_decl.module_name, impl_decl.protocol_name, protocol.module_name, protocol.name)) continue;
        for (impl_decl.methods) |method| {
            if (!std.mem.eql(u8, method.name, method_name)) continue;
            try appendTokenLocation(allocator, snapshot, locations, method.module_name, method.name_token);
        }
    }
}

fn collectProtocolImplementations(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    program: ast.Program,
    protocol: ast.ProtocolDecl,
    locations: *std.ArrayListUnmanaged(Location),
) !void {
    for (program.impls) |impl_decl| {
        if (!typeRefersTo(impl_decl.module_name, impl_decl.protocol_name, protocol.module_name, protocol.name)) continue;
        try appendTokenLocation(allocator, snapshot, locations, impl_decl.module_name, impl_decl.type_name.token);
    }
}

fn findProtocol(program: ast.Program, module_name: []const u8, name: []const u8) ?ast.ProtocolDecl {
    for (program.protocols) |protocol| {
        if (!std.mem.eql(u8, protocol.name, name)) continue;
        if (!std.mem.eql(u8, protocol.module_name, module_name)) continue;
        return protocol;
    }
    return null;
}

fn typeRefersTo(
    containing_module: []const u8,
    type_name: ast.TypeName,
    module_name: []const u8,
    name: []const u8,
) bool {
    if (!std.mem.eql(u8, type_name.name, name)) return false;
    const resolved_module = type_name.module_name orelse containing_module;
    return std.mem.eql(u8, resolved_module, module_name);
}

fn symbolAt(
    snapshot: *const analysis.Snapshot,
    module_name: []const u8,
    line: usize,
    character: usize,
) ?sema.SemanticSymbol {
    var selected: ?sema.SemanticSymbolFact = null;
    for (snapshot.symbol_facts) |fact| {
        if (!std.mem.eql(u8, fact.module_name, module_name)) continue;
        if (fact.line != line or character < fact.start or character > fact.end) continue;
        if (selected == null or (!fact.is_declaration and selected.?.is_declaration)) selected = fact;
    }
    return if (selected) |fact| fact.symbol else null;
}

fn appendTokenLocation(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    locations: *std.ArrayListUnmanaged(Location),
    module_name: []const u8,
    token: lexer.Token,
) !void {
    const path = pathForModule(snapshot, module_name) orelse return;
    const location = Location{
        .path = path,
        .position = .{
            .line = if (token.line > 0) token.line - 1 else 0,
            .start_offset = token.offset,
            .end_offset = token.end_offset,
        },
    };
    for (locations.items) |existing| {
        if (std.mem.eql(u8, existing.path, location.path) and
            existing.position.line == location.position.line and
            existing.position.start_offset == location.position.start_offset and
            existing.position.end_offset == location.position.end_offset) return;
    }
    try locations.append(allocator, location);
}

fn locationsJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    locations: []const Location,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    for (locations, 0..) |location, index| {
        if (index != 0) try out.append(allocator, ',');
        const uri = try presentation.pathToUriAlloc(allocator, location.path);
        defer allocator.free(uri);
        try out.appendSlice(allocator, "{\"uri\":");
        try out.print(allocator, "{f}", .{std.json.fmt(uri, .{})});
        try out.appendSlice(allocator, ",\"range\":");
        try appendRangeJson(&out, allocator, snapshot, location);
        try out.append(allocator, '}');
    }
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}

fn appendRangeJson(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    location: Location,
) !void {
    const source = snapshot.sources.sourceForPath(location.path) orelse {
        try out.print(
            allocator,
            "{{\"start\":{{\"line\":{},\"character\":{}}},\"end\":{{\"line\":{},\"character\":{}}}}}",
            .{ location.position.line, location.position.start_offset, location.position.line, location.position.end_offset },
        );
        return;
    };
    const start = presentation.positionAt(source.text, location.position.start_offset) orelse presentation.Position{
        .line = location.position.line,
        .character = location.position.start_offset,
    };
    const end = presentation.positionAt(source.text, location.position.end_offset) orelse presentation.Position{
        .line = location.position.line,
        .character = location.position.end_offset,
    };
    try out.print(
        allocator,
        "{{\"start\":{{\"line\":{},\"character\":{}}},\"end\":{{\"line\":{},\"character\":{}}}}}",
        .{ start.line, start.character, end.line, end.character },
    );
}

fn moduleForPath(snapshot: *const analysis.Snapshot, path: []const u8) ?[]const u8 {
    if (snapshot.current_module_name) |name| {
        if (pathForModule(snapshot, name)) |module_path| {
            if (std.mem.eql(u8, module_path, path)) return name;
        }
    }
    if (snapshot.loaded) |loaded| {
        for (loaded.source_paths, loaded.module_names) |source_path, module_name| {
            if (std.mem.eql(u8, source_path, path)) return module_name;
        }
    }
    return snapshot.current_module_name orelse "";
}

fn pathForModule(snapshot: *const analysis.Snapshot, module_name: []const u8) ?[]const u8 {
    if (snapshot.loaded) |loaded| {
        for (loaded.module_names, loaded.source_paths) |name, path| {
            if (std.mem.eql(u8, name, module_name)) return path;
        }
    }
    if (snapshot.current_module_name) |name| {
        if (std.mem.eql(u8, name, module_name)) {
            for (snapshot.dependencies) |path| return path;
        }
    }
    for (snapshot.dependencies) |path| return path;
    return null;
}
