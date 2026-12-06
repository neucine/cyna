const std = @import("std");
const analysis = @import("analysis.zig");
const ast = @import("../compiler/parser/ast.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const loader = @import("../compiler/loader.zig");
const sema = @import("../compiler/sema/sema.zig");
const session_mod = @import("../compiler/sema/session.zig");
const presentation = @import("presentation.zig");

const Declaration = session_mod.DeclarationSymbol;

const FunctionRegion = struct {
    declaration: Declaration,
    name_token: lexer.Token,
    start_offset: usize,
    end_offset: usize,
};

const CallGroup = struct {
    declaration: Declaration,
    ranges: std.ArrayListUnmanaged(lexer.Token) = .empty,

    fn deinit(self: *CallGroup, allocator: std.mem.Allocator) void {
        self.ranges.deinit(allocator);
    }
};

pub fn prepareJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    line: usize,
    character: usize,
    root_uri: []const u8,
) ![]u8 {
    const loaded = snapshot.loaded orelse return try allocator.dupe(u8, "[]");
    const module_name = snapshot.current_module_name orelse loaded.root_module_name;
    const symbol = symbolAt(snapshot.symbol_facts, module_name, line, character) orelse
        return try allocator.dupe(u8, "[]");
    const declaration = switch (symbol) {
        .declaration => |value| value,
        else => return try allocator.dupe(u8, "[]"),
    };
    const name_token = callableToken(loaded.program, declaration) orelse
        return try allocator.dupe(u8, "[]");

    var regions = try collectRegions(allocator, snapshot);
    defer regions.deinit(allocator);
    const region = findRegion(regions.items, declaration);

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    try appendItemObject(&out, allocator, snapshot, declaration, name_token, region, root_uri);
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}

pub fn incomingCallsJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    target: Declaration,
    root_uri: []const u8,
) ![]u8 {
    const loaded = snapshot.loaded orelse return try allocator.dupe(u8, "[]");
    var regions = try collectRegions(allocator, snapshot);
    defer regions.deinit(allocator);

    var groups: std.ArrayListUnmanaged(CallGroup) = .empty;
    defer {
        for (groups.items) |*group| group.deinit(allocator);
        groups.deinit(allocator);
    }

    for (snapshot.symbol_facts) |fact| {
        if (fact.is_declaration) continue;
        if (!sameDeclaration(fact.symbol, target)) continue;
        const token = tokenForFact(loaded, fact) orelse continue;
        if (!isCallToken(loaded, fact.module_name, token)) continue;
        const caller = containingRegion(regions.items, fact.module_name, token.offset) orelse continue;
        const group = try callGroup(&groups, allocator, caller.declaration);
        try appendUniqueToken(allocator, &group.ranges, token);
    }

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    var emitted = false;
    for (groups.items) |group| {
        const name_token = callableToken(loaded.program, group.declaration) orelse continue;
        if (emitted) try out.append(allocator, ',');
        emitted = true;
        const region = findRegion(regions.items, group.declaration);
        try out.appendSlice(allocator, "{\"from\":");
        try appendItemObject(&out, allocator, snapshot, group.declaration, name_token, region, root_uri);
        try out.appendSlice(allocator, ",\"fromRanges\":[");
        for (group.ranges.items, 0..) |token, range_index| {
            if (range_index != 0) try out.append(allocator, ',');
            try appendTokenRange(&out, allocator, snapshot, group.declaration.module_name, token);
        }
        try out.appendSlice(allocator, "]}");
    }
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}

pub fn outgoingCallsJson(
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    source: Declaration,
    root_uri: []const u8,
) ![]u8 {
    const loaded = snapshot.loaded orelse return try allocator.dupe(u8, "[]");
    var regions = try collectRegions(allocator, snapshot);
    defer regions.deinit(allocator);
    const source_region = findRegion(regions.items, source) orelse return try allocator.dupe(u8, "[]");

    var groups: std.ArrayListUnmanaged(CallGroup) = .empty;
    defer {
        for (groups.items) |*group| group.deinit(allocator);
        groups.deinit(allocator);
    }

    for (snapshot.symbol_facts) |fact| {
        if (fact.is_declaration) continue;
        if (!std.mem.eql(u8, fact.module_name, source.module_name)) continue;
        const token = tokenForFact(loaded, fact) orelse continue;
        if (token.offset < source_region.start_offset or token.offset > source_region.end_offset) continue;
        if (!isCallToken(loaded, fact.module_name, token)) continue;
        const declaration = switch (fact.symbol) {
            .declaration => |value| value,
            else => continue,
        };
        if (!isCallable(loaded.program, declaration)) continue;
        const group = try callGroup(&groups, allocator, declaration);
        try appendUniqueToken(allocator, &group.ranges, token);
    }

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    var emitted = false;
    for (groups.items) |group| {
        const name_token = callableToken(loaded.program, group.declaration) orelse continue;
        if (emitted) try out.append(allocator, ',');
        emitted = true;
        const region = findRegion(regions.items, group.declaration);
        try out.appendSlice(allocator, "{\"to\":");
        try appendItemObject(&out, allocator, snapshot, group.declaration, name_token, region, root_uri);
        try out.appendSlice(allocator, ",\"fromRanges\":[");
        for (group.ranges.items, 0..) |token, range_index| {
            if (range_index != 0) try out.append(allocator, ',');
            try appendTokenRange(&out, allocator, snapshot, source.module_name, token);
        }
        try out.appendSlice(allocator, "]}");
    }
    try out.append(allocator, ']');
    return try out.toOwnedSlice(allocator);
}

fn collectRegions(allocator: std.mem.Allocator, snapshot: *const analysis.Snapshot) !std.ArrayListUnmanaged(FunctionRegion) {
    const loaded = snapshot.loaded orelse return .empty;
    var regions: std.ArrayListUnmanaged(FunctionRegion) = .empty;
    errdefer regions.deinit(allocator);

    for (loaded.program.functions) |function| {
        if (function.is_extern) continue;
        try appendFunctionRegion(allocator, &regions, loaded, .{
            .module_name = function.module_name,
            .owner = function.owner,
            .name = function.name,
        }, function.name_token);
    }
    for (loaded.program.structs) |decl| {
        for (decl.methods) |method| {
            if (method.is_extern) continue;
            try appendFunctionRegion(allocator, &regions, loaded, .{
                .module_name = method.module_name,
                .owner = method.owner orelse decl.name,
                .name = method.name,
            }, method.name_token);
        }
    }
    for (loaded.program.impls) |decl| {
        for (decl.methods) |method| {
            try appendFunctionRegion(allocator, &regions, loaded, .{
                .module_name = method.module_name,
                .owner = method.owner orelse decl.method_owner,
                .name = method.name,
            }, method.name_token);
        }
    }
    return regions;
}

fn appendFunctionRegion(
    allocator: std.mem.Allocator,
    regions: *std.ArrayListUnmanaged(FunctionRegion),
    loaded: loader.LoadedProgram,
    declaration: Declaration,
    name_token: lexer.Token,
) !void {
    const tokens = tokensForModule(loaded, declaration.module_name) orelse return;
    const name_index = tokenIndex(tokens, name_token.offset) orelse return;
    var open_index: ?usize = null;
    var index = name_index + 1;
    while (index < tokens.len) : (index += 1) {
        switch (tokens[index].tag) {
            .l_brace => {
                open_index = index;
                break;
            },
            .semicolon, .eof => return,
            else => {},
        }
    }
    const open = open_index orelse return;
    var depth: usize = 1;
    index = open + 1;
    while (index < tokens.len) : (index += 1) {
        switch (tokens[index].tag) {
            .l_brace => depth += 1,
            .r_brace => {
                depth -= 1;
                if (depth == 0) {
                    try regions.append(allocator, .{
                        .declaration = declaration,
                        .name_token = name_token,
                        .start_offset = name_token.offset,
                        .end_offset = tokens[index].end_offset,
                    });
                    return;
                }
            },
            else => {},
        }
    }
}

fn callableToken(program: ast.Program, declaration: Declaration) ?lexer.Token {
    for (program.functions) |function| {
        if (sameDeclarationParts(declaration, function.module_name, function.owner, function.name)) return function.name_token;
    }
    for (program.structs) |decl| {
        for (decl.methods) |method| {
            if (sameDeclarationParts(declaration, method.module_name, method.owner orelse decl.name, method.name)) return method.name_token;
        }
    }
    for (program.impls) |decl| {
        for (decl.methods) |method| {
            if (sameDeclarationParts(declaration, method.module_name, method.owner orelse decl.method_owner, method.name)) return method.name_token;
        }
    }
    for (program.protocols) |decl| {
        for (decl.methods) |method| {
            if (sameDeclarationParts(declaration, decl.module_name, decl.name, method.name)) return method.name_token;
        }
    }
    return null;
}

fn isCallable(program: ast.Program, declaration: Declaration) bool {
    return callableToken(program, declaration) != null;
}

fn findRegion(regions: []const FunctionRegion, declaration: Declaration) ?FunctionRegion {
    for (regions) |region| {
        if (sameDeclarationParts(declaration, region.declaration.module_name, region.declaration.owner, region.declaration.name)) return region;
    }
    return null;
}

fn containingRegion(regions: []const FunctionRegion, module_name: []const u8, offset: usize) ?FunctionRegion {
    var result: ?FunctionRegion = null;
    for (regions) |region| {
        if (!std.mem.eql(u8, region.declaration.module_name, module_name)) continue;
        if (offset < region.start_offset or offset > region.end_offset) continue;
        if (result == null or region.end_offset - region.start_offset < result.?.end_offset - result.?.start_offset) {
            result = region;
        }
    }
    return result;
}

fn callGroup(groups: *std.ArrayListUnmanaged(CallGroup), allocator: std.mem.Allocator, declaration: Declaration) !*CallGroup {
    for (groups.items) |*group| {
        if (sameDeclarationParts(declaration, group.declaration.module_name, group.declaration.owner, group.declaration.name)) return group;
    }
    try groups.append(allocator, .{ .declaration = declaration });
    return &groups.items[groups.items.len - 1];
}

fn appendUniqueToken(allocator: std.mem.Allocator, tokens: *std.ArrayListUnmanaged(lexer.Token), candidate: lexer.Token) !void {
    for (tokens.items) |token| {
        if (token.offset == candidate.offset and token.end_offset == candidate.end_offset) return;
    }
    try tokens.append(allocator, candidate);
}

fn symbolAt(
    facts: []const sema.SemanticSymbolFact,
    module_name: []const u8,
    line: usize,
    character: usize,
) ?sema.SemanticSymbol {
    var selected: ?sema.SemanticSymbolFact = null;
    for (facts) |fact| {
        if (!std.mem.eql(u8, fact.module_name, module_name)) continue;
        if (fact.line != line or character < fact.start or character > fact.end) continue;
        if (selected == null or (!fact.is_declaration and selected.?.is_declaration)) selected = fact;
    }
    return if (selected) |fact| fact.symbol else null;
}

fn sameDeclaration(symbol: sema.SemanticSymbol, declaration: Declaration) bool {
    return switch (symbol) {
        .declaration => |value| sameDeclarationParts(declaration, value.module_name, value.owner, value.name),
        else => false,
    };
}

fn sameDeclarationParts(
    declaration: Declaration,
    module_name: []const u8,
    owner: ?[]const u8,
    name: []const u8,
) bool {
    if (!std.mem.eql(u8, declaration.module_name, module_name)) return false;
    if (!std.mem.eql(u8, declaration.name, name)) return false;
    if (declaration.owner == null or owner == null) return declaration.owner == null and owner == null;
    return std.mem.eql(u8, declaration.owner.?, owner.?);
}

fn tokenForFact(loaded: loader.LoadedProgram, fact: sema.SemanticSymbolFact) ?lexer.Token {
    const tokens = tokensForModule(loaded, fact.module_name) orelse return null;
    for (tokens) |token| {
        if (token.tag == .eof) continue;
        if (token.line == fact.line + 1 and token.column == fact.start + 1) return token;
    }
    return null;
}

fn isCallToken(loaded: loader.LoadedProgram, module_name: []const u8, token: lexer.Token) bool {
    const source = sourceForModule(loaded, module_name) orelse return false;
    var index = token.end_offset;
    while (index < source.len and (source[index] == ' ' or source[index] == '\t' or source[index] == '\r' or source[index] == '\n')) : (index += 1) {}
    if (index >= source.len) return false;
    return source[index] == '(' or source[index] == '<';
}

fn tokenIndex(tokens: []const lexer.Token, offset: usize) ?usize {
    for (tokens, 0..) |token, index| {
        if (token.offset == offset) return index;
    }
    return null;
}

fn tokensForModule(loaded: loader.LoadedProgram, module_name: []const u8) ?[]const lexer.Token {
    for (loaded.module_names, loaded.tokens) |name, tokens| {
        if (std.mem.eql(u8, name, module_name)) return tokens;
    }
    return null;
}

fn sourceForModule(loaded: loader.LoadedProgram, module_name: []const u8) ?[]const u8 {
    for (loaded.module_names, loaded.sources) |name, source| {
        if (std.mem.eql(u8, name, module_name)) return source;
    }
    return null;
}

fn pathForModule(snapshot: *const analysis.Snapshot, module_name: []const u8) ?[]const u8 {
    if (snapshot.loaded) |loaded| {
        for (loaded.module_names, loaded.source_paths) |name, path| {
            if (std.mem.eql(u8, name, module_name)) return path;
        }
    }
    return null;
}

fn appendItemObject(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    declaration: Declaration,
    name_token: lexer.Token,
    region: ?FunctionRegion,
    root_uri: []const u8,
) !void {
    const path = pathForModule(snapshot, declaration.module_name) orelse return error.UnknownModule;
    const uri = try presentation.pathToUriAlloc(allocator, path);
    defer allocator.free(uri);
    const range_start = if (region) |value| value.start_offset else name_token.offset;
    const range_end = if (region) |value| value.end_offset else name_token.end_offset;

    try out.appendSlice(allocator, "{\"name\":");
    try out.print(allocator, "{f}", .{std.json.fmt(declaration.name, .{})});
    try out.print(allocator, ",\"kind\":{}", .{@as(u8, if (declaration.owner != null) 6 else 12)});
    if (declaration.owner) |owner| {
        try out.appendSlice(allocator, ",\"detail\":");
        try out.print(allocator, "{f}", .{std.json.fmt(owner, .{})});
    }
    try out.appendSlice(allocator, ",\"uri\":");
    try out.print(allocator, "{f}", .{std.json.fmt(uri, .{})});
    try out.appendSlice(allocator, ",\"range\":");
    try appendRange(out, allocator, snapshot, declaration.module_name, range_start, range_end);
    try out.appendSlice(allocator, ",\"selectionRange\":");
    try appendRange(out, allocator, snapshot, declaration.module_name, name_token.offset, name_token.end_offset);
    try out.appendSlice(allocator, ",\"data\":{\"rootUri\":");
    try out.print(allocator, "{f}", .{std.json.fmt(root_uri, .{})});
    try out.appendSlice(allocator, ",\"moduleName\":");
    try out.print(allocator, "{f}", .{std.json.fmt(declaration.module_name, .{})});
    try out.appendSlice(allocator, ",\"owner\":");
    if (declaration.owner) |owner| {
        try out.print(allocator, "{f}", .{std.json.fmt(owner, .{})});
    } else {
        try out.appendSlice(allocator, "null");
    }
    try out.appendSlice(allocator, ",\"name\":");
    try out.print(allocator, "{f}", .{std.json.fmt(declaration.name, .{})});
    try out.appendSlice(allocator, "}}");
}

fn appendTokenRange(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    module_name: []const u8,
    token: lexer.Token,
) !void {
    try appendRange(out, allocator, snapshot, module_name, token.offset, token.end_offset);
}

fn appendRange(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    snapshot: *const analysis.Snapshot,
    module_name: []const u8,
    start_offset: usize,
    end_offset: usize,
) !void {
    const path = pathForModule(snapshot, module_name) orelse return error.UnknownModule;
    const source = snapshot.sources.sourceForPath(path) orelse return error.UnknownSource;
    const start = presentation.positionAt(source.text, start_offset) orelse return error.InvalidPosition;
    const end = presentation.positionAt(source.text, end_offset) orelse return error.InvalidPosition;
    try out.print(
        allocator,
        "{{\"start\":{{\"line\":{},\"character\":{}}},\"end\":{{\"line\":{},\"character\":{}}}}}",
        .{ start.line, start.character, end.line, end.character },
    );
}
