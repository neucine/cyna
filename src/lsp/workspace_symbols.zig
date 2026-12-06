const std = @import("std");
const compat = @import("../compat.zig");
const compiler_diagnostics = @import("../compiler/diagnostics.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const parser = @import("../compiler/parser/parser.zig");
const ast = @import("../compiler/parser/ast.zig");
const presentation = @import("presentation.zig");
const session_mod = @import("session.zig");

const default_max_files = 4096;
const default_max_symbols = 200;
const max_file_bytes = 1024 * 1024;

const SymbolKind = struct {
    const method = 6;
    const field = 8;
    const enum_kind = 10;
    const interface_kind = 11;
    const function = 12;
    const variable = 13;
    const constant = 14;
    const enum_member = 22;
    const struct_kind = 23;
    const type_parameter = 26;
};

pub const Options = struct {
    max_files: usize = default_max_files,
    max_symbols: usize = default_max_symbols,
};

const excluded_directories = [_][]const u8{
    ".git",
    ".hg",
    ".svn",
    ".zig-cache",
    ".zig-cache-copy",
    "zig-out",
    "node_modules",
};

pub fn json(
    allocator: std.mem.Allocator,
    root_path: []const u8,
    query: []const u8,
    session: *session_mod.Session,
) ![]u8 {
    return jsonWithOptions(allocator, root_path, query, session, .{});
}

pub fn jsonWithOptions(
    allocator: std.mem.Allocator,
    root_path: []const u8,
    query: []const u8,
    session: *session_mod.Session,
    options: Options,
) ![]u8 {
    var builder = Builder{
        .allocator = allocator,
        .query = query,
        .max_symbols = options.max_symbols,
    };
    errdefer builder.deinit();
    try builder.payload.append(allocator, '[');

    var dir = compat.openDirAbsolute(root_path, .{ .iterate = true }) catch {
        try builder.payload.append(allocator, ']');
        return builder.payload.toOwnedSlice(allocator);
    };
    defer compat.closeDir(dir);

    var walker = try dir.walk(allocator);
    defer walker.deinit();

    var scanned_files: usize = 0;
    while (try compat.walkerNext(&walker)) |entry| {
        if (builder.count >= options.max_symbols) break;
        if (entry.kind != .file) continue;
        if (!std.mem.endsWith(u8, entry.path, ".cy")) continue;
        if (hasExcludedComponent(entry.path)) continue;
        if (scanned_files >= options.max_files) break;
        scanned_files += 1;

        const path = try std.fs.path.join(allocator, &.{ root_path, entry.path });
        defer allocator.free(path);
        try appendFileSymbols(&builder, session, path);
    }

    try builder.payload.append(allocator, ']');
    return builder.payload.toOwnedSlice(allocator);
}

const Builder = struct {
    allocator: std.mem.Allocator,
    query: []const u8,
    payload: std.ArrayListUnmanaged(u8) = .empty,
    count: usize = 0,
    max_symbols: usize = default_max_symbols,
    needs_comma: bool = false,

    fn deinit(self: *Builder) void {
        self.payload.deinit(self.allocator);
    }

    fn append(
        self: *Builder,
        uri: []const u8,
        name: []const u8,
        container: ?[]const u8,
        kind: u8,
        token: lexer.Token,
    ) !void {
        if (self.count >= self.max_symbols) return;
        if (!matchesQuery(self.query, name, container)) return;

        if (self.needs_comma) try self.payload.append(self.allocator, ',') else self.needs_comma = true;

        const line = if (token.line > 0) token.line - 1 else 0;
        const start_char = if (token.column > 0) token.column - 1 else 0;
        const end_char = if (token.end_column > 0) token.end_column - 1 else start_char + 1;
        try self.payload.print(
            self.allocator,
            "{{\"name\":{f},\"kind\":{},\"location\":{{\"uri\":{f},\"range\":{{\"start\":{{\"line\":{},\"character\":{}}},\"end\":{{\"line\":{},\"character\":{}}}}}}}",
            .{
                std.json.fmt(name, .{}),
                kind,
                std.json.fmt(uri, .{}),
                line,
                start_char,
                line,
                if (end_char > start_char) end_char else start_char + 1,
            },
        );
        if (container) |value| {
            try self.payload.print(self.allocator, ",\"containerName\":{f}", .{std.json.fmt(value, .{})});
        }
        try self.payload.append(self.allocator, '}');
        self.count += 1;
    }
};

fn appendFileSymbols(builder: *Builder, session: *session_mod.Session, path: []const u8) !void {
    const open_text = session.documentTextForPath(path);
    const text = open_text orelse compat.readFileAlloc(builder.allocator, path, max_file_bytes) catch return;
    defer if (open_text == null) builder.allocator.free(text);

    const tokens = lexer.lexAll(builder.allocator, text) catch return;
    defer builder.allocator.free(tokens);

    var diagnostic_context = compiler_diagnostics.Context.discarded();
    var program = parser.parseWithDiagnostics(builder.allocator, path, text, tokens, &diagnostic_context) catch return;
    defer program.deinit(builder.allocator);

    const uri = presentation.pathToUriAlloc(builder.allocator, path) catch return;
    defer builder.allocator.free(uri);
    try appendProgramSymbols(builder, uri, program);
}

fn appendProgramSymbols(builder: *Builder, uri: []const u8, program: ast.Program) !void {
    for (program.aliases) |decl| {
        try builder.append(uri, decl.name, null, SymbolKind.type_parameter, decl.name_token);
    }
    for (program.globals) |decl| {
        try builder.append(
            uri,
            decl.name,
            null,
            if (decl.is_mutable) SymbolKind.variable else SymbolKind.constant,
            decl.name_token,
        );
    }
    for (program.asm_consts) |decl| {
        try builder.append(uri, decl.name, null, SymbolKind.constant, decl.name_token);
    }
    for (program.enums) |decl| {
        try builder.append(uri, decl.name, null, SymbolKind.enum_kind, decl.name_token);
        for (decl.cases) |case_decl| {
            try builder.append(uri, case_decl.name, decl.name, SymbolKind.enum_member, case_decl.name_token);
        }
    }
    for (program.unions) |decl| {
        try builder.append(uri, decl.name, null, SymbolKind.struct_kind, decl.name_token);
        for (decl.fields) |field| {
            try builder.append(uri, field.name, decl.name, SymbolKind.field, field.name_token);
        }
    }
    for (program.protocols) |decl| {
        try builder.append(uri, decl.name, null, SymbolKind.interface_kind, decl.name_token);
        for (decl.associated_types) |associated| {
            try builder.append(uri, associated.name, decl.name, SymbolKind.type_parameter, associated.name_token);
        }
        for (decl.methods) |method| {
            try builder.append(uri, method.name, decl.name, SymbolKind.method, method.name_token);
        }
    }
    for (program.structs) |decl| {
        try builder.append(uri, decl.name, null, SymbolKind.struct_kind, decl.name_token);
        for (decl.fields) |field| {
            try builder.append(uri, field.name, decl.name, SymbolKind.field, field.name_token);
        }
        for (decl.methods) |method| {
            try builder.append(uri, method.name, decl.name, SymbolKind.method, method.name_token);
        }
    }
    for (program.impls) |decl| {
        for (decl.methods) |method| {
            try builder.append(uri, method.name, decl.type_name.name, SymbolKind.method, method.name_token);
        }
    }
    for (program.functions) |decl| {
        try builder.append(uri, decl.name, null, SymbolKind.function, decl.name_token);
    }
}

fn matchesQuery(query: []const u8, name: []const u8, container: ?[]const u8) bool {
    if (query.len == 0) return true;
    if (containsIgnoreCase(name, query)) return true;
    const owner = container orelse return false;
    if (containsIgnoreCase(owner, query)) return true;
    if (std.mem.indexOfScalar(u8, query, '.')) |dot| {
        return containsIgnoreCase(owner, query[0..dot]) and
            containsIgnoreCase(name, query[dot + 1 ..]);
    }
    return false;
}

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (haystack.len < needle.len) return false;
    var start: usize = 0;
    while (start + needle.len <= haystack.len) : (start += 1) {
        var matches = true;
        for (needle, 0..) |byte, index| {
            if (std.ascii.toLower(haystack[start + index]) != std.ascii.toLower(byte)) {
                matches = false;
                break;
            }
        }
        if (matches) return true;
    }
    return false;
}

fn hasExcludedComponent(path: []const u8) bool {
    var components = std.mem.splitScalar(u8, path, std.fs.path.sep);
    while (components.next()) |component| {
        for (excluded_directories) |excluded| {
            if (std.mem.eql(u8, component, excluded)) return true;
        }
    }
    return false;
}
