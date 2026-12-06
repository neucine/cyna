const std = @import("std");
const analysis = @import("analysis.zig");
const compat = @import("../compat.zig");
const diagnostics = @import("../compiler/diagnostics.zig");
const doc_comments = @import("../compiler/doc_comments.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const loader = @import("../compiler/loader.zig");
const ast = @import("../compiler/parser/ast.zig");

const ActiveCall = struct {
    callee: []const u8,
    active_parameter: usize,
    paren_depth: usize,
    brace_depth: usize,
    qualifier: ?[]const u8,
};

const View = struct {
    program: ast.Program,
    current_module: []const u8,
    module_names: []const []const u8 = &.{},
    module_sources: []const []const u8 = &.{},
};

pub fn fromSemanticSnapshotJson(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    snapshot: *const analysis.Snapshot,
    line: usize,
    character: usize,
) ![]u8 {
    const call = (try findActiveCall(allocator, text, line, character)) orelse return try allocator.dupe(u8, "null");
    if (snapshot.loaded) |loaded| {
        return buildResponse(allocator, .{
            .program = loaded.program,
            .current_module = snapshot.current_module_name orelse loaded.root_module_name,
            .module_names = loaded.module_names,
            .module_sources = loaded.sources,
        }, call);
    }

    var owned_loaded: ?loader.LoadedProgram = null;
    defer if (owned_loaded) |loaded| loaded.deinit(allocator);
    if (try loadProbeProgram(allocator, path, text, line, character, call)) |loaded| {
        owned_loaded = loaded;
        return buildResponse(allocator, .{
            .program = loaded.program,
            .current_module = loaded.root_module_name,
            .module_names = loaded.module_names,
            .module_sources = loaded.sources,
        }, call);
    }
    return try allocator.dupe(u8, "null");
}

pub fn json(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    line: usize,
    character: usize,
) ![]u8 {
    const call = (try findActiveCall(allocator, text, line, character)) orelse return try allocator.dupe(u8, "null");

    compat.access(path, .{}) catch return try allocator.dupe(u8, "null");
    const canonical_path = compat.cwdRealpathAlloc(allocator, path) catch return try allocator.dupe(u8, "null");
    defer allocator.free(canonical_path);

    var loaded = loader.loadProgramWithOptions(allocator, canonical_path, .{
        .allow_test_root = std.mem.endsWith(u8, path, ".test.cy"),
        .diagnostic_context = diagnostics.Context.discarded(),
    }) catch return try allocator.dupe(u8, "null");
    defer loaded.deinit(allocator);

    return buildResponse(allocator, .{
        .program = loaded.program,
        .current_module = loaded.root_module_name,
        .module_names = loaded.module_names,
        .module_sources = loaded.sources,
    }, call);
}

fn loadProbeProgram(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    line: usize,
    character: usize,
    call: ActiveCall,
) !?loader.LoadedProgram {
    const probe = try buildProbeText(allocator, text, line, character, call);
    defer allocator.free(probe);

    compat.access(path, .{}) catch return null;
    const canonical_path = compat.cwdRealpathAlloc(allocator, path) catch return null;
    defer allocator.free(canonical_path);
    return loader.loadProgramWithRootSourceOptions(allocator, canonical_path, probe, .{
        .allow_test_root = std.mem.endsWith(u8, path, ".test.cy"),
        .diagnostic_context = diagnostics.Context.discarded(),
    }) catch null;
}

fn buildResponse(
    allocator: std.mem.Allocator,
    view: View,
    call: ActiveCall,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"signatures\":[");
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer {
        var iterator = seen.keyIterator();
        while (iterator.next()) |key| allocator.free(key.*);
        seen.deinit(allocator);
    }
    var needs_comma = false;
    var signature_count: usize = 0;

    const qualifier_is_module = if (call.qualifier) |qualifier| qualifierIsModule(view, qualifier) else false;
    if (call.qualifier == null or qualifier_is_module) {
        for (view.program.functions) |function| {
            if (function.owner != null) continue;
            if (!std.mem.eql(u8, function.name, call.callee)) continue;
            if (call.qualifier) |qualifier| {
                if (!functionAppearsInQualifier(view, function, qualifier)) continue;
            } else if (!functionVisibleUnqualified(view, function)) continue;
            try appendFunctionSignature(allocator, &out, &seen, &needs_comma, &signature_count, view, function);
        }
    } else {
        for (view.program.structs) |decl| {
            for (decl.methods) |method| {
                if (!std.mem.eql(u8, method.name, call.callee)) continue;
                try appendFunctionSignature(allocator, &out, &seen, &needs_comma, &signature_count, view, method);
            }
        }
        for (view.program.impls) |impl| {
            for (impl.methods) |method| {
                if (!std.mem.eql(u8, method.name, call.callee)) continue;
                try appendFunctionSignature(allocator, &out, &seen, &needs_comma, &signature_count, view, method);
            }
        }
    }

    if (signature_count == 0) return try allocator.dupe(u8, "null");
    const active_parameter = @min(call.active_parameter, 255);
    try out.print(allocator, "],\"activeSignature\":0,\"activeParameter\":{}}}", .{active_parameter});
    return try out.toOwnedSlice(allocator);
}

fn functionAppearsInQualifier(view: View, function: ast.Function, qualifier: []const u8) bool {
    if (std.mem.eql(u8, qualifier, view.current_module)) return true;
    for (view.program.module_infos) |info| {
        for (info.imports) |decl| {
            if (decl.items.len != 0) continue;
            const local_name = decl.local_name orelse lastPathSegment(decl.path);
            if (std.mem.eql(u8, local_name, qualifier) and std.mem.eql(u8, decl.path, function.module_name)) return true;
        }
    }
    return false;
}

fn functionVisibleUnqualified(view: View, function: ast.Function) bool {
    if (std.mem.eql(u8, function.module_name, view.current_module)) return true;
    for (view.program.module_infos) |info| {
        for (info.imports) |decl| {
            for (decl.items) |item| {
                const local_name = item.local_name orelse item.name;
                if (std.mem.eql(u8, local_name, function.name) and std.mem.eql(u8, decl.path, function.module_name)) return true;
            }
        }
    }
    return false;
}

fn qualifierIsModule(view: View, qualifier: []const u8) bool {
    for (view.program.module_infos) |info| {
        for (info.imports) |decl| {
            if (decl.items.len != 0) continue;
            const local_name = decl.local_name orelse lastPathSegment(decl.path);
            if (std.mem.eql(u8, local_name, qualifier)) return true;
        }
    }
    return false;
}

fn appendFunctionSignature(
    allocator: std.mem.Allocator,
    out: *std.ArrayListUnmanaged(u8),
    seen: *std.StringHashMapUnmanaged(void),
    needs_comma: *bool,
    signature_count: *usize,
    view: View,
    function: ast.Function,
) !void {
    const label = try functionLabel(allocator, function);
    defer allocator.free(label);
    const entry = try seen.getOrPut(allocator, label);
    if (entry.found_existing) return;
    entry.key_ptr.* = try allocator.dupe(u8, label);

    if (needs_comma.*) try out.append(allocator, ',');
    needs_comma.* = true;
    signature_count.* += 1;

    try out.appendSlice(allocator, "{\"label\":");
    try out.print(allocator, "{f}", .{std.json.fmt(label, .{})});
    if (function.doc) |span| {
        for (view.module_names, view.module_sources) |name, source| {
            if (!std.mem.eql(u8, name, function.module_name)) continue;
            const documentation = doc_comments.render(allocator, source, span) catch break;
            defer allocator.free(documentation);
            try out.print(allocator, ",\"documentation\":{{\"kind\":\"markdown\",\"value\":{f}}}", .{std.json.fmt(documentation, .{})});
            break;
        }
    }
    try out.appendSlice(allocator, ",\"parameters\":[");
    for (function.params, 0..) |param, index| {
        if (index != 0) try out.append(allocator, ',');
        const type_text = try typeNameAlloc(allocator, param.type_name);
        defer allocator.free(type_text);
        const parameter = try std.fmt.allocPrint(allocator, "{s}: {s}", .{
            param.name,
            type_text,
        });
        defer allocator.free(parameter);
        try out.appendSlice(allocator, "{\"label\":");
        try out.print(allocator, "{f}", .{std.json.fmt(parameter, .{})});
        try out.append(allocator, '}');
    }
    try out.appendSlice(allocator, "]}");
}

fn functionLabel(allocator: std.mem.Allocator, function: ast.Function) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.print(allocator, "fn {s}(", .{function.name});
    for (function.params, 0..) |param, index| {
        if (index != 0) try out.appendSlice(allocator, ", ");
        try out.print(allocator, "{s}: ", .{param.name});
        try appendTypeName(allocator, &out, param.type_name);
    }
    try out.append(allocator, ')');
    if (function.return_type) |return_type| {
        try out.appendSlice(allocator, ": ");
        try appendTypeName(allocator, &out, return_type);
    }
    return try out.toOwnedSlice(allocator);
}

fn typeNameAlloc(allocator: std.mem.Allocator, ty: ast.TypeName) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try appendTypeName(allocator, &out, ty);
    return try out.toOwnedSlice(allocator);
}

fn appendTypeName(
    allocator: std.mem.Allocator,
    out: *std.ArrayListUnmanaged(u8),
    ty: ast.TypeName,
) !void {
    if (ty.raw_target) |target| {
        try out.append(allocator, '*');
        try appendTypeName(allocator, out, target.*);
    } else {
        if (ty.is_ref) try out.append(allocator, '&');
        if (ty.is_optional) try out.append(allocator, '?');
    }
    if (ty.module_name) |module_name| try out.print(allocator, "{s}.", .{module_name});
    try out.appendSlice(allocator, ty.name);
    if (ty.args.len != 0) {
        try out.append(allocator, '<');
        for (ty.args, 0..) |arg, index| {
            if (index != 0) try out.appendSlice(allocator, ", ");
            try appendTypeName(allocator, out, arg);
        }
        try out.append(allocator, '>');
    }
}

fn findActiveCall(
    allocator: std.mem.Allocator,
    text: []const u8,
    line: usize,
    character: usize,
) !?ActiveCall {
    const offset = positionOffset(text, line, character) orelse return null;
    const tokens = lexer.lexAll(allocator, text) catch return null;
    defer allocator.free(tokens);

    const Frame = struct {
        open_index: usize,
        commas: usize,
        bracket_depth: usize,
        brace_depth: usize,
    };
    var stack: std.ArrayListUnmanaged(Frame) = .empty;
    defer stack.deinit(allocator);
    var paren_depth: usize = 0;
    var bracket_depth: usize = 0;
    var brace_depth: usize = 0;

    for (tokens, 0..) |token, index| {
        if (token.offset >= offset) break;
        switch (token.tag) {
            .l_paren => {
                try stack.append(allocator, .{
                    .open_index = index,
                    .commas = 0,
                    .bracket_depth = bracket_depth,
                    .brace_depth = brace_depth,
                });
                paren_depth += 1;
            },
            .l_bracket => bracket_depth += 1,
            .r_bracket => if (bracket_depth > 0) {
                bracket_depth -= 1;
            },
            .l_brace => brace_depth += 1,
            .r_brace => if (brace_depth > 0) {
                brace_depth -= 1;
            },
            .comma => if (stack.items.len != 0) {
                const frame_ptr = &stack.items[stack.items.len - 1];
                if (bracket_depth == frame_ptr.bracket_depth and brace_depth == frame_ptr.brace_depth) {
                    frame_ptr.commas += 1;
                }
            },
            .r_paren => {
                if (stack.items.len != 0) _ = stack.pop();
                if (paren_depth > 0) paren_depth -= 1;
            },
            else => {},
        }
    }

    if (stack.items.len == 0) return null;
    const frame = stack.items[stack.items.len - 1];
    const callee = calleeBeforeParen(tokens, frame.open_index) orelse return null;
    const qualifier = qualifierBeforeToken(tokens, callee.index);
    return .{
        .callee = callee.token.lexeme,
        .active_parameter = frame.commas,
        .paren_depth = paren_depth,
        .brace_depth = brace_depth,
        .qualifier = qualifier,
    };
}

const Callee = struct {
    index: usize,
    token: lexer.Token,
};

fn calleeBeforeParen(tokens: []const lexer.Token, open_index: usize) ?Callee {
    if (open_index == 0) return null;
    var index = open_index - 1;
    if (tokens[index].tag == .greater) {
        var depth: usize = 0;
        while (index > 0) : (index -= 1) {
            switch (tokens[index].tag) {
                .greater => depth += 1,
                .less => {
                    depth -= 1;
                    if (depth == 0) {
                        if (index == 0) return null;
                        index -= 1;
                        break;
                    }
                },
                else => {},
            }
        }
    }
    if (tokens[index].tag != .identifier) return null;
    if (index > 0 and tokens[index - 1].tag == .keyword_fn) return null;
    return .{ .index = index, .token = tokens[index] };
}

fn qualifierBeforeToken(tokens: []const lexer.Token, token_index: usize) ?[]const u8 {
    if (token_index < 2 or tokens[token_index - 1].tag != .dot or tokens[token_index - 2].tag != .identifier) return null;
    return tokens[token_index - 2].lexeme;
}

fn buildProbeText(
    allocator: std.mem.Allocator,
    text: []const u8,
    line: usize,
    character: usize,
    call: ActiveCall,
) ![]u8 {
    const offset = positionOffset(text, line, character) orelse text.len;
    var after = offset;
    while (after < text.len and (text[after] == ' ' or text[after] == '\t' or text[after] == '\r')) after += 1;
    const needs_closer = after == text.len or text[after] == '\n' or text[after] == '}';

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, text[0..offset]);
    try out.appendSlice(allocator, "__cyna_signature_arg__");
    if (needs_closer) {
        var depth = call.paren_depth;
        while (depth > 0) : (depth -= 1) try out.append(allocator, ')');
        try out.append(allocator, ';');
        depth = call.brace_depth;
        while (depth > 0) : (depth -= 1) try out.append(allocator, '}');
        try out.append(allocator, '\n');
    }
    try out.appendSlice(allocator, text[offset..]);
    return try out.toOwnedSlice(allocator);
}

fn positionOffset(text: []const u8, line: usize, character: usize) ?usize {
    var current_line: usize = 0;
    var line_start: usize = 0;
    var index: usize = 0;
    while (index <= text.len) : (index += 1) {
        if (index == text.len or text[index] == '\n') {
            if (current_line == line) {
                const line_end = index;
                const line_text = text[line_start..line_end];
                return line_start + @min(character, line_text.len);
            }
            current_line += 1;
            line_start = index + 1;
        }
    }
    return null;
}

fn lastPathSegment(path: []const u8) []const u8 {
    const index = std.mem.lastIndexOfScalar(u8, path, '.') orelse return path;
    return path[index + 1 ..];
}
