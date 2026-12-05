const std = @import("std");
const analysis = @import("analysis.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const presentation = @import("presentation.zig");
const sema = @import("../compiler/sema/sema.zig");

pub const Error = error{
    InvalidName,
    DuplicateName,
    UnknownSymbol,
};

const Position = struct {
    line: usize,
    start: usize,
    end: usize,
};

const Location = struct {
    path: []const u8,
    range: Position,
};

const DeclarationLocation = struct {
    path: []const u8,
    range: Position,
};

const Selection = struct {
    allocator: std.mem.Allocator,
    module_name: []const u8,
    symbols: std.ArrayListUnmanaged(sema.SemanticSymbol) = .empty,

    fn deinit(self: *Selection) void {
        self.symbols.deinit(self.allocator);
        self.* = undefined;
    }
};

pub fn referencesJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    path: []const u8,
    line: usize,
    character: usize,
    include_declaration: bool,
) ![]u8 {
    var selection = try findSelection(allocator, snapshot, path, line, character) orelse
        return try allocator.dupe(u8, "[]");
    defer selection.deinit();

    var locations: std.ArrayListUnmanaged(Location) = .empty;
    defer locations.deinit(allocator);
    try collectLocations(allocator, snapshot, selection, include_declaration, &locations);

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    for (locations.items, 0..) |location, index| {
        if (index != 0) try out.append(allocator, ',');
        const uri = try presentation.pathToUriAlloc(allocator, location.path);
        defer allocator.free(uri);
        try out.appendSlice(allocator, "{\"uri\":");
        try out.print(allocator, "{f}", .{std.json.fmt(uri, .{})});
        try out.appendSlice(allocator, ",\"range\":");
        try appendRangeJson(&out, allocator, location.range);
        try out.append(allocator, '}');
    }
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}

pub fn definitionJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    path: []const u8,
    line: usize,
    character: usize,
) ![]u8 {
    var selection = try findSelection(allocator, snapshot, path, line, character) orelse
        return try allocator.dupe(u8, "null");
    defer selection.deinit();

    const declaration = findDeclaration(snapshot, selection) orelse return try allocator.dupe(u8, "null");
    const uri = try presentation.pathToUriAlloc(allocator, declaration.path);
    defer allocator.free(uri);

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"uri\":");
    try out.print(allocator, "{f}", .{std.json.fmt(uri, .{})});
    try out.appendSlice(allocator, ",\"range\":");
    try appendRangeJson(&out, allocator, declaration.range);
    try out.append(allocator, '}');
    return try out.toOwnedSlice(allocator);
}

pub fn prepareRenameJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    path: []const u8,
    line: usize,
    character: usize,
) ![]u8 {
    var selection = try findSelection(allocator, snapshot, path, line, character) orelse
        return try allocator.dupe(u8, "null");
    defer selection.deinit();

    const declaration = findDeclaration(snapshot, selection) orelse return try allocator.dupe(u8, "null");
    const name = nameAt(snapshot, declaration.path, declaration.range) orelse return try allocator.dupe(u8, "null");

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"range\":");
    try appendRangeJson(&out, allocator, declaration.range);
    try out.appendSlice(allocator, ",\"placeholder\":");
    try out.print(allocator, "{f}", .{std.json.fmt(name, .{})});
    try out.append(allocator, '}');
    return try out.toOwnedSlice(allocator);
}

pub fn renameJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    path: []const u8,
    line: usize,
    character: usize,
    new_name: []const u8,
) ![]u8 {
    if (!try validIdentifier(allocator, new_name)) return Error.InvalidName;

    var selection = try findSelection(allocator, snapshot, path, line, character) orelse return Error.UnknownSymbol;
    defer selection.deinit();

    if (hasDuplicateName(snapshot, selection, new_name)) return Error.DuplicateName;

    var locations: std.ArrayListUnmanaged(Location) = .empty;
    defer locations.deinit(allocator);
    try collectLocations(allocator, snapshot, selection, true, &locations);
    if (locations.items.len == 0) return Error.UnknownSymbol;

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"changes\":{");
    var emitted_paths = std.StringHashMapUnmanaged(void){};
    defer emitted_paths.deinit(allocator);
    var emitted_any = false;
    for (locations.items) |location| {
        if (emitted_paths.contains(location.path)) continue;
        try emitted_paths.put(allocator, location.path, {});
        if (emitted_any) try out.append(allocator, ',');
        emitted_any = true;
        const uri = try presentation.pathToUriAlloc(allocator, location.path);
        defer allocator.free(uri);
        try out.print(allocator, "{f}:[", .{std.json.fmt(uri, .{})});
        var first_edit = true;
        for (locations.items) |edit_location| {
            if (!std.mem.eql(u8, edit_location.path, location.path)) continue;
            if (!first_edit) try out.append(allocator, ',');
            first_edit = false;
            try out.appendSlice(allocator, "{\"range\":");
            try appendRangeJson(&out, allocator, edit_location.range);
            try out.appendSlice(allocator, ",\"newText\":");
            try out.print(allocator, "{f}", .{std.json.fmt(new_name, .{})});
            try out.append(allocator, '}');
        }
        try out.append(allocator, ']');
    }
    try out.appendSlice(allocator, "}}");
    return try out.toOwnedSlice(allocator);
}

fn findSelection(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    path: []const u8,
    line: usize,
    character: usize,
) !?Selection {
    const module_name = moduleForPath(snapshot, path) orelse "";
    var selected: ?sema.SemanticSymbolFact = null;
    for (snapshot.symbol_facts) |fact| {
        if (!std.mem.eql(u8, fact.module_name, module_name)) continue;
        if (fact.line != line or character < fact.start or character > fact.end) continue;
        if (selected == null or (!fact.is_declaration and selected.?.is_declaration)) selected = fact;
    }
    const fact = selected orelse return null;

    var selection = Selection{ .allocator = allocator, .module_name = module_name };
    errdefer selection.deinit();
    try selection.symbols.append(allocator, fact.symbol);

    if (fact.symbol == .binding and fact.is_declaration) {
        for (snapshot.symbol_facts) |candidate| {
            if (!candidate.is_declaration or candidate.module_name.len != module_name.len) continue;
            if (!std.mem.eql(u8, candidate.module_name, module_name)) continue;
            if (candidate.line != fact.line or candidate.start != fact.start or candidate.end != fact.end) continue;
            if (candidate.symbol != .binding or !sameSymbol(candidate.symbol, fact.symbol)) {
                if (!containsSymbol(selection.symbols.items, candidate.symbol)) try selection.symbols.append(allocator, candidate.symbol);
            }
        }
    }
    return selection;
}

fn collectLocations(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    selection: Selection,
    include_declaration: bool,
    locations: *std.ArrayListUnmanaged(Location),
) !void {
    for (snapshot.symbol_facts) |fact| {
        if (fact.is_declaration and !include_declaration) continue;
        if (!containsSymbol(selection.symbols.items, fact.symbol)) continue;
        const path = pathForModule(snapshot, fact.module_name, null) orelse continue;
        const location = Location{
            .path = path,
            .range = .{ .line = fact.line, .start = fact.start, .end = fact.end },
        };
        if (!containsLocation(locations.items, location)) try locations.append(allocator, location);
    }
}

fn findDeclaration(snapshot: *const analysis.Snapshot, selection: Selection) ?DeclarationLocation {
    for (snapshot.symbol_facts) |fact| {
        if (!fact.is_declaration) continue;
        if (!containsSymbol(selection.symbols.items, fact.symbol)) continue;
        const path = pathForModule(snapshot, fact.module_name, null) orelse continue;
        return .{
            .path = path,
            .range = .{ .line = fact.line, .start = fact.start, .end = fact.end },
        };
    }
    return null;
}

fn hasDuplicateName(
    snapshot: *const analysis.Snapshot,
    selection: Selection,
    new_name: []const u8,
) bool {
    const target_symbol = selection.symbols.items[0];
    const target_module = symbolModule(target_symbol) orelse return false;
    const target_owner = symbolOwner(target_symbol);
    for (snapshot.symbol_facts) |fact| {
        if (!fact.is_declaration) continue;
        if (!std.mem.eql(u8, fact.module_name, target_module)) continue;
        if (containsSymbol(selection.symbols.items, fact.symbol)) continue;
        if (!sameOwner(symbolOwner(fact.symbol), target_owner)) continue;
        const symbol_name = symbolName(fact.symbol) orelse continue;
        if (!std.mem.eql(u8, symbol_name, new_name)) continue;
        return true;
    }
    return false;
}

fn containsSymbol(symbols: []const sema.SemanticSymbol, candidate: sema.SemanticSymbol) bool {
    for (symbols) |symbol| {
        if (sameSymbol(symbol, candidate)) return true;
    }
    return false;
}

fn sameSymbol(a: sema.SemanticSymbol, b: sema.SemanticSymbol) bool {
    if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
    return switch (a) {
        .binding => |id| id == b.binding,
        .declaration => |decl| std.mem.eql(u8, decl.module_name, b.declaration.module_name) and
            optionalEql(decl.owner, b.declaration.owner) and
            std.mem.eql(u8, decl.name, b.declaration.name),
        .field => |member| sameMember(member, b.field),
        .enum_case => |member| sameMember(member, b.enum_case),
        .union_case => |member| sameMember(member, b.union_case),
    };
}

fn sameMember(a: sema.MemberSymbol, b: sema.MemberSymbol) bool {
    return std.mem.eql(u8, a.module_name, b.module_name) and
        std.mem.eql(u8, a.owner, b.owner) and
        std.mem.eql(u8, a.name, b.name);
}

fn symbolName(symbol: sema.SemanticSymbol) ?[]const u8 {
    return switch (symbol) {
        .binding => null,
        .declaration => |decl| decl.name,
        .field => |member| member.name,
        .enum_case => |member| member.name,
        .union_case => |member| member.name,
    };
}

fn symbolModule(symbol: sema.SemanticSymbol) ?[]const u8 {
    return switch (symbol) {
        .binding => null,
        .declaration => |decl| decl.module_name,
        .field => |member| member.module_name,
        .enum_case => |member| member.module_name,
        .union_case => |member| member.module_name,
    };
}

fn symbolOwner(symbol: sema.SemanticSymbol) ?[]const u8 {
    return switch (symbol) {
        .binding => null,
        .declaration => |decl| decl.owner,
        .field => |member| member.owner,
        .enum_case => |member| member.owner,
        .union_case => |member| member.owner,
    };
}

fn sameOwner(a: ?[]const u8, b: ?[]const u8) bool {
    if (a == null or b == null) return a == null and b == null;
    return std.mem.eql(u8, a.?, b.?);
}

fn containsLocation(locations: []const Location, candidate: Location) bool {
    for (locations) |location| {
        if (location.range.line == candidate.range.line and
            location.range.start == candidate.range.start and
            location.range.end == candidate.range.end and
            std.mem.eql(u8, location.path, candidate.path)) return true;
    }
    return false;
}

fn optionalEql(a: ?[]const u8, b: ?[]const u8) bool {
    if (a == null or b == null) return a == null and b == null;
    return std.mem.eql(u8, a.?, b.?);
}

fn moduleForPath(snapshot: *const analysis.Snapshot, path: []const u8) ?[]const u8 {
    if (snapshot.current_module_name) |name| {
        if (pathForModule(snapshot, name, null)) |module_path| {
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

fn pathForModule(snapshot: *const analysis.Snapshot, module_name: []const u8, fallback: ?[]const u8) ?[]const u8 {
    if (snapshot.loaded) |loaded| {
        for (loaded.module_names, loaded.source_paths) |name, path| {
            if (std.mem.eql(u8, name, module_name)) return path;
        }
    }
    if (snapshot.current_module_name) |name| {
        if (std.mem.eql(u8, name, module_name)) return fallback orelse rootPath(snapshot);
    }
    if (snapshot.loaded == null and snapshot.current_module_name == null) {
        return fallback orelse rootPath(snapshot);
    }
    return fallback;
}

fn rootPath(snapshot: *const analysis.Snapshot) ?[]const u8 {
    for (snapshot.dependencies) |path| return path;
    return null;
}

fn nameAt(snapshot: *const analysis.Snapshot, path: []const u8, position: Position) ?[]const u8 {
    const source = snapshot.sources.sourceForPath(path) orelse return null;
    var line_start: usize = 0;
    var current_line: usize = 0;
    var index: usize = 0;
    while (index <= source.text.len) : (index += 1) {
        if (index == source.text.len or source.text[index] == '\n') {
            if (current_line == position.line) {
                const line = source.text[line_start..index];
                if (position.start > position.end or position.end > line.len) return null;
                return line[position.start..position.end];
            }
            current_line += 1;
            line_start = index + 1;
        }
    }
    return null;
}

fn validIdentifier(allocator: std.mem.Allocator, name: []const u8) !bool {
    if (name.len == 0) return false;
    for (name) |byte| {
        if (!std.ascii.isAlphanumeric(byte) and byte != '_') return false;
    }
    if (std.ascii.isDigit(name[0])) return false;
    const tokens = lexer.lexAll(allocator, name) catch return false;
    defer allocator.free(tokens);
    if (tokens.len == 0 or tokens[0].tag != .identifier) return false;
    const first_start = if (tokens[0].column > 0) tokens[0].column - 1 else 0;
    const first_end = if (tokens[0].end_column > tokens[0].column) tokens[0].end_column - 1 else first_start;
    if (first_start != 0 or first_end != name.len) return false;
    return tokens.len == 1 or tokens[1].tag == .eof;
}

fn appendRangeJson(out: *std.ArrayList(u8), allocator: std.mem.Allocator, range: Position) !void {
    try out.print(
        allocator,
        "{{\"start\":{{\"line\":{},\"character\":{}}},\"end\":{{\"line\":{},\"character\":{}}}}}",
        .{ range.line, range.start, range.line, range.end },
    );
}
