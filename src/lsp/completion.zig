const std = @import("std");
const analysis = @import("analysis.zig");
const compat = @import("../compat.zig");
const compiler_diagnostics = @import("../compiler/diagnostics.zig");
const doc_comments = @import("../compiler/doc_comments.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const loader = @import("../compiler/loader.zig");
const parser = @import("../compiler/parser/parser.zig");
const ast = @import("../compiler/parser/ast.zig");
const sema = @import("../compiler/sema/sema.zig");

const max_source_bytes = 4 * 1024 * 1024;

const CompletionKind = struct {
    const method = 2;
    const function = 3;
    const field = 5;
    const variable = 6;
    const interface_kind = 8;
    const module = 9;
    const enum_kind = 13;
    const keyword = 14;
    const enum_member = 20;
    const constant = 21;
    const struct_kind = 22;
    const type_parameter = 25;
};

const keywords = [_][]const u8{
    "fn",
    "struct",
    "enum",
    "flags",
    "union",
    "interface",
    "impl",
    "type",
    "const",
    "var",
    "return",
    "if",
    "else",
    "while",
    "for",
    "continue",
    "in",
    "switch",
    "throw",
    "catch",
    "yield",
    "pub",
    "import",
    "from",
    "extern",
    "export",
    "try",
    "check",
    "copy",
    "defer",
    "drop",
    "new",
    "unchecked",
    "using",
    "alloc",
    "scoped",
    "distinct",
    "comptime",
    "asm",
    "is",
    "as",
    "and",
    "or",
    "not",
    "true",
    "false",
    "none",
};

const View = struct {
    program: ast.Program,
    current_module: []const u8,
    tokens: []const lexer.Token,
    source: []const u8,
    module_names: []const []const u8 = &.{},
    module_sources: []const []const u8 = &.{},
    hover_facts: []const sema.SemanticHoverFact = &.{},
};

const Cursor = struct {
    line: usize,
    character: usize,
    offset: usize,
    line_text: []const u8,
    prefix_start: usize,
    prefix: []const u8,
    qualifier: ?[]const u8,
};

const Binding = struct {
    name: []const u8,
    type_name: ?ast.TypeName = null,
    init: ?*ast.Expr = null,
    token_line: usize,
    token_start: usize,
    is_param: bool,
};

const OwnerKind = enum {
    module,
    struct_decl,
    union_decl,
    enum_decl,
    protocol_decl,
    alias,
};

const Owner = struct {
    kind: OwnerKind,
    module_name: []const u8,
    name: []const u8,
};

const CandidateSink = struct {
    allocator: std.mem.Allocator,
    payload: *std.ArrayListUnmanaged(u8),
    seen: std.StringHashMapUnmanaged(void) = .empty,
    needs_comma: bool = false,

    fn deinit(self: *CandidateSink) void {
        self.seen.deinit(self.allocator);
    }

    fn add(
        self: *CandidateSink,
        name: []const u8,
        kind: u8,
        detail: ?[]const u8,
        documentation: ?[]const u8,
        sort_group: u8,
    ) !void {
        if (name.len == 0) return;
        const entry = try self.seen.getOrPut(self.allocator, name);
        if (entry.found_existing) return;

        if (self.needs_comma) try self.payload.append(self.allocator, ',');
        self.needs_comma = true;

        const sort_text = try std.fmt.allocPrint(self.allocator, "{}_{s}", .{ sort_group, name });
        defer self.allocator.free(sort_text);

        try self.payload.appendSlice(self.allocator, "{\"label\":");
        try self.payload.print(self.allocator, "{f}", .{std.json.fmt(name, .{})});
        try self.payload.print(self.allocator, ",\"kind\":{},\"sortText\":", .{kind});
        try self.payload.print(self.allocator, "{f}", .{std.json.fmt(sort_text, .{})});
        if (detail) |value| {
            if (value.len != 0) {
                try self.payload.appendSlice(self.allocator, ",\"detail\":");
                try self.payload.print(self.allocator, "{f}", .{std.json.fmt(value, .{})});
            }
        }
        if (documentation) |value| {
            if (value.len != 0) {
                try self.payload.appendSlice(self.allocator, ",\"documentation\":");
                try self.payload.print(self.allocator, "{f}", .{std.json.fmt(value, .{})});
            }
        }
        try self.payload.append(self.allocator, '}');
    }
};

pub fn fromSemanticSnapshotJson(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    snapshot: *const analysis.Snapshot,
    line: usize,
    character: usize,
) ![]u8 {
    if (snapshot.loaded) |loaded| {
        const current_module = snapshot.current_module_name orelse loaded.root_module_name;
        if (sourceForModule(loaded, current_module)) |source| {
            if (std.mem.eql(u8, source, text)) {
                return completeLoaded(allocator, text, loaded, current_module, snapshot.hover_facts, line, character);
            }
        }
    }
    return completionJson(allocator, path, text, line, character);
}

pub fn completionJson(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    line: usize,
    character: usize,
) ![]u8 {
    const cursor = cursorAt(text, line, character) orelse return try allocator.dupe(u8, "[]");
    if (isCommentLine(cursor.line_text) or isStringAt(text, cursor.offset)) {
        return try allocator.dupe(u8, "[]");
    }

    const probe = try buildProbeSource(allocator, text, cursor);
    defer allocator.free(probe);

    compat.access(path, .{}) catch return keywordListJson(allocator);

    const canonical_path = compat.cwdRealpathAlloc(allocator, path) catch {
        return keywordListJson(allocator);
    };
    defer allocator.free(canonical_path);

    const diagnostic_context = compiler_diagnostics.Context.discarded();
    var loaded = loader.loadProgramWithRootSourceOptions(allocator, canonical_path, probe, .{
        .allow_test_root = std.mem.endsWith(u8, path, ".test.cy"),
        .diagnostic_context = diagnostic_context,
    }) catch {
        return completionFromStandaloneSource(allocator, path, text, probe, cursor);
    };
    defer loaded.deinit(allocator);

    const current_module = loaded.root_module_name;
    const source = sourceForModule(loaded, current_module) orelse probe;
    const tokens = tokensForModule(loaded, current_module) orelse return try keywordListJson(allocator);
    return completeView(allocator, lineAt(text, cursor.line) orelse cursor.line_text, cursor, .{
        .program = loaded.program,
        .current_module = current_module,
        .tokens = tokens,
        .source = source,
        .module_names = loaded.module_names,
        .module_sources = loaded.sources,
    });
}

fn completeLoaded(
    allocator: std.mem.Allocator,
    text: []const u8,
    loaded: loader.LoadedProgram,
    current_module: []const u8,
    hover_facts: []const sema.SemanticHoverFact,
    line: usize,
    character: usize,
) ![]u8 {
    const cursor = cursorAt(text, line, character) orelse return try allocator.dupe(u8, "[]");
    if (isCommentLine(cursor.line_text) or isStringAt(text, cursor.offset)) {
        return try allocator.dupe(u8, "[]");
    }
    const source = sourceForModule(loaded, current_module) orelse return try keywordListJson(allocator);
    const tokens = tokensForModule(loaded, current_module) orelse return try keywordListJson(allocator);
    return completeView(allocator, cursor.line_text, cursor, .{
        .program = loaded.program,
        .current_module = current_module,
        .tokens = tokens,
        .source = source,
        .module_names = loaded.module_names,
        .module_sources = loaded.sources,
        .hover_facts = hover_facts,
    });
}

fn completionFromStandaloneSource(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    probe: []const u8,
    cursor: Cursor,
) ![]u8 {
    const tokens = lexer.lexAll(allocator, probe) catch return try keywordListJson(allocator);
    defer allocator.free(tokens);

    var diagnostic_context = compiler_diagnostics.Context.discarded();
    var program = parser.parseWithDiagnostics(allocator, path, probe, tokens, &diagnostic_context) catch {
        return keywordListJson(allocator);
    };
    defer program.deinit(allocator);

    return completeView(allocator, text[lineStart(text, cursor.line)..lineEnd(text, cursor.line)], cursor, .{
        .program = program,
        .current_module = "",
        .tokens = tokens,
        .source = probe,
    });
}

fn completeView(
    allocator: std.mem.Allocator,
    line_text: []const u8,
    cursor: Cursor,
    view: View,
) ![]u8 {
    var payload: std.ArrayListUnmanaged(u8) = .empty;
    errdefer payload.deinit(allocator);
    try payload.append(allocator, '[');

    var sink = CandidateSink{ .allocator = allocator, .payload = &payload };
    defer sink.deinit();

    const adjusted_cursor = Cursor{
        .line = cursor.line,
        .character = cursor.character,
        .offset = cursor.offset,
        .line_text = line_text,
        .prefix_start = cursor.prefix_start,
        .prefix = cursor.prefix,
        .qualifier = cursor.qualifier,
    };

    if (adjusted_cursor.qualifier) |qualifier| {
        try appendMemberCandidates(allocator, &sink, view, adjusted_cursor, qualifier);
    } else {
        try appendScopedBindings(allocator, &sink, view, adjusted_cursor);
        try appendCurrentModuleSymbols(allocator, &sink, view);
        try appendImportCandidates(allocator, &sink, view);
        for (keywords) |keyword| {
            try sink.add(keyword, CompletionKind.keyword, null, null, 9);
        }
    }

    try payload.append(allocator, ']');
    return try payload.toOwnedSlice(allocator);
}

fn appendScopedBindings(
    allocator: std.mem.Allocator,
    sink: *CandidateSink,
    view: View,
    cursor: Cursor,
) !void {
    const current_function = enclosingFunction(view, cursor.offset) orelse return;
    const current_stack = blockStackAt(allocator, view.tokens, cursor.offset) catch return;
    defer allocator.free(current_stack);

    for (current_function.params) |param| {
        const detail = try bindingDetail(allocator, param.name, param.type_name, true);
        defer allocator.free(detail);
        try sink.add(param.name, CompletionKind.variable, detail, null, 0);
    }

    for (current_function.body) |stmt| {
        try appendBindingsInStmt(allocator, sink, view, stmt, cursor.offset, current_stack);
    }
}

fn appendBindingsInStmt(
    allocator: std.mem.Allocator,
    sink: *CandidateSink,
    view: View,
    stmt: ast.Stmt,
    cursor_offset: usize,
    current_stack: []const usize,
) !void {
    switch (stmt) {
        .local => |local| {
            if (local.name_token.offset >= cursor_offset) return;
            const local_stack = blockStackAt(allocator, view.tokens, local.name_token.offset) catch return;
            defer allocator.free(local_stack);
            if (!isPrefixStack(local_stack, current_stack)) return;
            const detail = try localDetail(allocator, view, local);
            defer allocator.free(detail);
            try sink.add(local.name, CompletionKind.variable, detail, null, 0);
        },
        .@"for" => |for_stmt| {
            const body_range = statementBodyRange(view.tokens, for_stmt.name_token.offset) orelse return;
            if (cursor_offset <= body_range.open or cursor_offset >= body_range.close) return;
            const detail = try std.fmt.allocPrint(allocator, "for {s}", .{for_stmt.name});
            defer allocator.free(detail);
            try sink.add(for_stmt.name, CompletionKind.variable, detail, null, 0);
        },
        .unchecked => |body| {
            for (body) |child| try appendBindingsInStmt(allocator, sink, view, child, cursor_offset, current_stack);
        },
        .@"if" => |if_stmt| {
            for (if_stmt.then_body) |child| try appendBindingsInStmt(allocator, sink, view, child, cursor_offset, current_stack);
            for (if_stmt.else_body) |child| try appendBindingsInStmt(allocator, sink, view, child, cursor_offset, current_stack);
        },
        .@"while" => |while_stmt| {
            for (while_stmt.body) |child| try appendBindingsInStmt(allocator, sink, view, child, cursor_offset, current_stack);
        },
        .@"switch" => |switch_stmt| {
            for (switch_stmt.cases) |case| {
                for (case.body) |child| try appendBindingsInStmt(allocator, sink, view, child, cursor_offset, current_stack);
            }
            for (switch_stmt.else_body) |child| try appendBindingsInStmt(allocator, sink, view, child, cursor_offset, current_stack);
        },
        .using_alloc => |using_alloc| {
            for (using_alloc.body) |child| try appendBindingsInStmt(allocator, sink, view, child, cursor_offset, current_stack);
        },
        else => {},
    }
}

fn appendMemberCandidates(
    allocator: std.mem.Allocator,
    sink: *CandidateSink,
    view: View,
    cursor: Cursor,
    qualifier: []const u8,
) !void {
    const owner = resolveQualifier(allocator, view, cursor, qualifier) orelse return;
    try appendOwnerMembers(allocator, sink, view, owner);
}

fn appendOwnerMembers(
    allocator: std.mem.Allocator,
    sink: *CandidateSink,
    view: View,
    owner: Owner,
) !void {
    switch (owner.kind) {
        .module => try appendModuleSymbols(
            allocator,
            sink,
            view,
            owner.module_name,
            !std.mem.eql(u8, owner.module_name, view.current_module),
        ),
        .struct_decl => {
            const public_only = !std.mem.eql(u8, owner.module_name, view.current_module);
            const source = viewSourceForModule(view, owner.module_name) orelse view.source;
            for (view.program.structs) |decl| {
                if (!sameOwner(decl.module_name, decl.name, owner)) continue;
                for (decl.fields) |field| {
                    if (public_only and !field.is_pub) continue;
                    const type_text = try typeNameAlloc(allocator, field.type_name);
                    defer allocator.free(type_text);
                    const detail = try std.fmt.allocPrint(allocator, "{s}: {s}", .{
                        field.name,
                        type_text,
                    });
                    defer allocator.free(detail);
                    const documentation = try renderDoc(allocator, source, field.doc);
                    defer if (documentation) |value| allocator.free(value);
                    try sink.add(field.name, CompletionKind.field, detail, documentation, 0);
                }
                for (decl.methods) |method| {
                    if (public_only and !method.is_pub) continue;
                    const detail = try functionDetail(allocator, method);
                    defer allocator.free(detail);
                    const documentation = try renderDoc(allocator, source, method.doc);
                    defer if (documentation) |value| allocator.free(value);
                    try sink.add(method.name, CompletionKind.method, detail, documentation, 1);
                }
            }
            for (view.program.impls) |impl| {
                if (!std.mem.eql(u8, impl.module_name, owner.module_name)) continue;
                if (!typeMatchesOwner(impl.type_name, owner)) continue;
                for (impl.methods) |method| {
                    if (public_only and !method.is_pub) continue;
                    const detail = try functionDetail(allocator, method);
                    defer allocator.free(detail);
                    const documentation = try renderDoc(allocator, source, method.doc);
                    defer if (documentation) |value| allocator.free(value);
                    try sink.add(method.name, CompletionKind.method, detail, documentation, 1);
                }
            }
        },
        .union_decl => {
            const public_only = !std.mem.eql(u8, owner.module_name, view.current_module);
            const source = viewSourceForModule(view, owner.module_name) orelse view.source;
            for (view.program.unions) |decl| {
                if (!sameOwner(decl.module_name, decl.name, owner)) continue;
                for (decl.fields) |field| {
                    const detail = if (field.type_name) |ty| blk: {
                        const type_text = try typeNameAlloc(allocator, ty);
                        defer allocator.free(type_text);
                        break :blk try std.fmt.allocPrint(allocator, "{s}: {s}", .{ field.name, type_text });
                    } else try std.fmt.allocPrint(allocator, "{s}", .{field.name});
                    defer allocator.free(detail);
                    const documentation = try renderDoc(allocator, source, field.doc);
                    defer if (documentation) |value| allocator.free(value);
                    try sink.add(field.name, CompletionKind.field, detail, documentation, 0);
                }
            }
            _ = public_only;
        },
        .enum_decl => {
            const source = viewSourceForModule(view, owner.module_name) orelse view.source;
            for (view.program.enums) |decl| {
                if (!sameOwner(decl.module_name, decl.name, owner)) continue;
                for (decl.cases) |case_decl| {
                    const documentation = try renderDoc(allocator, source, case_decl.doc);
                    defer if (documentation) |value| allocator.free(value);
                    try sink.add(case_decl.name, CompletionKind.enum_member, null, documentation, 0);
                }
            }
        },
        .protocol_decl => {
            const source = viewSourceForModule(view, owner.module_name) orelse view.source;
            for (view.program.protocols) |decl| {
                if (!sameOwner(decl.module_name, decl.name, owner)) continue;
                for (decl.associated_types) |associated| {
                    try sink.add(associated.name, CompletionKind.type_parameter, "associated type", null, 0);
                }
                for (decl.methods) |method| {
                    const detail = try protocolMethodDetail(allocator, method);
                    defer allocator.free(detail);
                    const documentation = try renderDoc(allocator, source, method.doc);
                    defer if (documentation) |value| allocator.free(value);
                    try sink.add(method.name, CompletionKind.method, detail, documentation, 1);
                }
            }
        },
        .alias => {
            const alias = findAlias(view.program, owner.module_name, owner.name) orelse return;
            if (resolveTypeOwner(allocator, view, owner.module_name, alias.target, 0)) |target| {
                try appendOwnerMembers(allocator, sink, view, target);
            }
        },
    }
}

fn appendCurrentModuleSymbols(
    allocator: std.mem.Allocator,
    sink: *CandidateSink,
    view: View,
) !void {
    try appendModuleSymbols(allocator, sink, view, view.current_module, false);
}

fn appendImportCandidates(
    allocator: std.mem.Allocator,
    sink: *CandidateSink,
    view: View,
) !void {
    const info = moduleInfo(view.program, view.current_module) orelse return;
    for (info.imports) |decl| {
        if (decl.items.len == 0) {
            const alias = decl.local_name orelse lastPathSegment(decl.path);
            const detail = try std.fmt.allocPrint(allocator, "module {s}", .{decl.path});
            defer allocator.free(detail);
            try sink.add(alias, CompletionKind.module, detail, null, 2);
            continue;
        }
        for (decl.items) |item| {
            const label = item.local_name orelse item.name;
            const detail = try std.fmt.allocPrint(allocator, "{s}.{s}", .{ decl.path, item.name });
            defer allocator.free(detail);
            try sink.add(label, CompletionKind.constant, detail, null, 2);
        }
    }
}

fn appendModuleSymbols(
    allocator: std.mem.Allocator,
    sink: *CandidateSink,
    view: View,
    module_name: []const u8,
    public_only: bool,
) !void {
    const source = viewSourceForModule(view, module_name) orelse view.source;
    for (view.program.aliases) |decl| {
        if (!std.mem.eql(u8, decl.module_name, module_name)) continue;
        if (public_only and !decl.is_pub) continue;
        const target_text = try typeNameAlloc(allocator, decl.target);
        defer allocator.free(target_text);
        const detail = try std.fmt.allocPrint(allocator, "type {s} = {s}", .{
            decl.name,
            target_text,
        });
        defer allocator.free(detail);
        const documentation = try renderDoc(allocator, source, decl.doc);
        defer if (documentation) |value| allocator.free(value);
        try sink.add(decl.name, CompletionKind.type_parameter, detail, documentation, 1);
    }
    for (view.program.globals) |decl| {
        if (!std.mem.eql(u8, decl.module_name, module_name)) continue;
        if (public_only and !decl.is_pub) continue;
        const detail = try globalDetail(allocator, decl);
        defer allocator.free(detail);
        const documentation = try renderDoc(allocator, source, decl.doc);
        defer if (documentation) |value| allocator.free(value);
        try sink.add(decl.name, if (decl.is_mutable) CompletionKind.variable else CompletionKind.constant, detail, documentation, 1);
    }
    for (view.program.enums) |decl| {
        if (!std.mem.eql(u8, decl.module_name, module_name)) continue;
        if (public_only and !decl.is_pub) continue;
        const detail = try std.fmt.allocPrint(allocator, "enum {s}", .{decl.name});
        defer allocator.free(detail);
        const documentation = try renderDoc(allocator, source, decl.doc);
        defer if (documentation) |value| allocator.free(value);
        try sink.add(decl.name, CompletionKind.enum_kind, detail, documentation, 1);
    }
    for (view.program.unions) |decl| {
        if (!std.mem.eql(u8, decl.module_name, module_name)) continue;
        if (public_only and !decl.is_pub) continue;
        const detail = try std.fmt.allocPrint(allocator, "union {s}", .{decl.name});
        defer allocator.free(detail);
        const documentation = try renderDoc(allocator, source, decl.doc);
        defer if (documentation) |value| allocator.free(value);
        try sink.add(decl.name, CompletionKind.struct_kind, detail, documentation, 1);
    }
    for (view.program.protocols) |decl| {
        if (!std.mem.eql(u8, decl.module_name, module_name)) continue;
        if (public_only and !decl.is_pub) continue;
        const detail = try std.fmt.allocPrint(allocator, "interface {s}", .{decl.name});
        defer allocator.free(detail);
        const documentation = try renderDoc(allocator, source, decl.doc);
        defer if (documentation) |value| allocator.free(value);
        try sink.add(decl.name, CompletionKind.interface_kind, detail, documentation, 1);
    }
    for (view.program.structs) |decl| {
        if (!std.mem.eql(u8, decl.module_name, module_name)) continue;
        if (public_only and !decl.is_pub) continue;
        const detail = try std.fmt.allocPrint(allocator, "struct {s}", .{decl.name});
        defer allocator.free(detail);
        const documentation = try renderDoc(allocator, source, decl.doc);
        defer if (documentation) |value| allocator.free(value);
        try sink.add(decl.name, CompletionKind.struct_kind, detail, documentation, 1);
    }
    for (view.program.functions) |decl| {
        if (!std.mem.eql(u8, decl.module_name, module_name)) continue;
        if (decl.owner != null) continue;
        if (public_only and !decl.is_pub) continue;
        const detail = try functionDetail(allocator, decl);
        defer allocator.free(detail);
        const documentation = try renderDoc(allocator, source, decl.doc);
        defer if (documentation) |value| allocator.free(value);
        try sink.add(decl.name, CompletionKind.function, detail, documentation, 1);
    }
}

fn resolveQualifier(
    allocator: std.mem.Allocator,
    view: View,
    cursor: Cursor,
    qualifier: []const u8,
) ?Owner {
    var segments = std.mem.splitScalar(u8, qualifier, '.');
    const first = std.mem.trim(u8, segments.next() orelse return null, " \t");
    if (first.len == 0) return null;

    var owner = resolveNameOwner(allocator, view, cursor, first) orelse return null;
    while (segments.next()) |raw_segment| {
        const segment = std.mem.trim(u8, raw_segment, " \t");
        if (segment.len == 0) continue;
        owner = resolveMemberOwner(allocator, view, owner, segment, 0) orelse return null;
    }
    return owner;
}

fn resolveNameOwner(
    allocator: std.mem.Allocator,
    view: View,
    cursor: Cursor,
    name: []const u8,
) ?Owner {
    const info = moduleInfo(view.program, view.current_module);
    if (info) |module| {
        if (resolveImportedModule(module.imports, name)) |module_name| {
            return .{ .kind = .module, .module_name = module_name, .name = module_name };
        }
    }
    if (visibleBinding(view, cursor, name)) |binding| {
        if (ownerForBinding(allocator, view, binding)) |owner| return owner;
    }
    for (view.program.globals) |decl| {
        if (!std.mem.eql(u8, decl.module_name, view.current_module) or !std.mem.eql(u8, decl.name, name)) continue;
        if (decl.type_name) |ty| return resolveTypeOwner(allocator, view, view.current_module, ty, 0);
    }
    return findTypeOwner(allocator, view, view.current_module, name, 0);
}

fn ownerForBinding(
    allocator: std.mem.Allocator,
    view: View,
    binding: Binding,
) ?Owner {
    if (binding.type_name) |ty| {
        return resolveTypeOwner(allocator, view, view.current_module, ty, 0);
    }
    if (factTypeAt(view, binding.token_line, binding.token_start)) |spelling| {
        if (baseTypeName(spelling)) |base| {
            return findTypeOwner(allocator, view, view.current_module, base, 0);
        }
    }
    if (binding.init) |init| {
        return ownerForInitializer(allocator, view, init, 0);
    }
    return null;
}

fn ownerForInitializer(
    allocator: std.mem.Allocator,
    view: View,
    expr: *const ast.Expr,
    depth: usize,
) ?Owner {
    if (depth > 8) return null;
    return switch (expr.*) {
        .struct_literal => |literal| if (literal.type_path) |path|
            resolveTypeOwner(allocator, view, view.current_module, path, 0)
        else
            null,
        .new_owned => |literal| if (literal.type_path) |path|
            resolveTypeOwner(allocator, view, view.current_module, path, 0)
        else
            null,
        .name => |name| blk: {
            for (view.program.globals) |decl| {
                if (!std.mem.eql(u8, decl.module_name, view.current_module) or !std.mem.eql(u8, decl.name, name.text)) continue;
                if (decl.type_name) |ty| break :blk resolveTypeOwner(allocator, view, view.current_module, ty, 0);
                if (decl.init) |init| break :blk ownerForInitializer(allocator, view, init, depth + 1);
            }
            break :blk null;
        },
        .cast => |cast| resolveTypeOwner(allocator, view, view.current_module, cast.target, 0),
        .unary => |unary| ownerForInitializer(allocator, view, unary.expr, depth + 1),
        .@"try" => |try_expr| ownerForInitializer(allocator, view, try_expr.expr, depth + 1),
        .call => |call| ownerForCall(allocator, view, call, depth + 1),
        .method_call => |call| blk: {
            const object_owner = ownerForInitializer(allocator, view, call.object, depth + 1) orelse break :blk null;
            break :blk methodReturnOwner(allocator, view, object_owner, call.method, depth + 1);
        },
        else => null,
    };
}

fn ownerForCall(
    allocator: std.mem.Allocator,
    view: View,
    call: ast.Call,
    depth: usize,
) ?Owner {
    if (call.subject) |subject| {
        const subject_owner = resolveTypeOwner(allocator, view, view.current_module, subject, depth + 1) orelse return null;
        return methodReturnOwner(allocator, view, subject_owner, call.callee, depth + 1);
    }

    if (call.owner) |owner_name| {
        if (moduleInfo(view.program, view.current_module)) |info| {
            if (resolveImportedModule(info.imports, owner_name)) |module_name| {
                return functionReturnOwner(allocator, view, module_name, call.callee, depth + 1);
            }
        }
        if (findTypeOwner(allocator, view, view.current_module, owner_name, depth + 1)) |type_owner| {
            return methodReturnOwner(allocator, view, type_owner, call.callee, depth + 1);
        }
        return functionReturnOwner(allocator, view, owner_name, call.callee, depth + 1);
    }

    if (functionReturnOwner(allocator, view, view.current_module, call.callee, depth + 1)) |owner| return owner;
    if (moduleInfo(view.program, view.current_module)) |info| {
        for (info.imports) |decl| {
            for (decl.items) |item| {
                const local_name = item.local_name orelse item.name;
                if (!std.mem.eql(u8, local_name, call.callee)) continue;
                return functionReturnOwner(allocator, view, decl.path, item.name, depth + 1);
            }
        }
    }
    return null;
}

fn functionReturnOwner(
    allocator: std.mem.Allocator,
    view: View,
    module_name: []const u8,
    name: []const u8,
    depth: usize,
) ?Owner {
    for (view.program.functions) |function| {
        if (function.owner != null) continue;
        if (!std.mem.eql(u8, function.module_name, module_name) or !std.mem.eql(u8, function.name, name)) continue;
        const return_type = function.return_type orelse return null;
        return resolveTypeOwner(allocator, view, module_name, return_type, depth + 1);
    }
    return null;
}

fn methodReturnOwner(
    allocator: std.mem.Allocator,
    view: View,
    owner: Owner,
    name: []const u8,
    depth: usize,
) ?Owner {
    if (depth > 8) return null;
    for (view.program.structs) |decl| {
        if (!sameOwner(decl.module_name, decl.name, owner)) continue;
        for (decl.methods) |method| {
            if (!std.mem.eql(u8, method.name, name)) continue;
            const return_type = method.return_type orelse return null;
            return resolveTypeOwner(allocator, view, owner.module_name, return_type, depth + 1);
        }
    }
    for (view.program.impls) |impl| {
        if (!std.mem.eql(u8, impl.module_name, owner.module_name)) continue;
        if (!typeMatchesOwner(impl.type_name, owner)) continue;
        for (impl.methods) |method| {
            if (!std.mem.eql(u8, method.name, name)) continue;
            const return_type = method.return_type orelse return null;
            return resolveTypeOwner(allocator, view, owner.module_name, return_type, depth + 1);
        }
    }
    if (owner.kind == .alias) {
        const alias = findAlias(view.program, owner.module_name, owner.name) orelse return null;
        const target = resolveTypeOwner(allocator, view, owner.module_name, alias.target, depth + 1) orelse return null;
        return methodReturnOwner(allocator, view, target, name, depth + 1);
    }
    return null;
}

fn resolveMemberOwner(
    allocator: std.mem.Allocator,
    view: View,
    owner: Owner,
    name: []const u8,
    depth: usize,
) ?Owner {
    if (depth > 8) return null;
    switch (owner.kind) {
        .module => return findTypeOwner(allocator, view, owner.module_name, name, depth + 1),
        .struct_decl => {
            for (view.program.structs) |decl| {
                if (!sameOwner(decl.module_name, decl.name, owner)) continue;
                for (decl.fields) |field| {
                    if (!std.mem.eql(u8, field.name, name)) continue;
                    return resolveTypeOwner(allocator, view, owner.module_name, field.type_name, depth + 1);
                }
            }
        },
        .union_decl => {
            for (view.program.unions) |decl| {
                if (!sameOwner(decl.module_name, decl.name, owner)) continue;
                for (decl.fields) |field| {
                    if (!std.mem.eql(u8, field.name, name)) continue;
                    const ty = field.type_name orelse return null;
                    return resolveTypeOwner(allocator, view, owner.module_name, ty, depth + 1);
                }
            }
        },
        .alias => {
            const alias = findAlias(view.program, owner.module_name, owner.name) orelse return null;
            const target = resolveTypeOwner(allocator, view, owner.module_name, alias.target, depth + 1) orelse return null;
            return resolveMemberOwner(allocator, view, target, name, depth + 1);
        },
        else => {},
    }
    return null;
}

fn resolveTypeOwner(
    allocator: std.mem.Allocator,
    view: View,
    owner_module: []const u8,
    ty: ast.TypeName,
    depth: usize,
) ?Owner {
    if (depth > 8) return null;
    const target = baseTypeName(ty.name) orelse return null;

    if (ty.module_name) |module_name| {
        if (moduleInfo(view.program, owner_module)) |info| {
            if (resolveImportedModule(info.imports, module_name)) |resolved| {
                return findTypeOwner(allocator, view, resolved, target, depth + 1);
            }
        }
        return findTypeOwner(allocator, view, module_name, target, depth + 1);
    }

    if (findTypeOwner(allocator, view, owner_module, target, depth + 1)) |owner| return owner;

    if (moduleInfo(view.program, owner_module)) |info| {
        for (info.imports) |decl| {
            for (decl.items) |item| {
                const local_name = item.local_name orelse item.name;
                if (!std.mem.eql(u8, local_name, target)) continue;
                return findTypeOwner(allocator, view, decl.path, item.name, depth + 1);
            }
        }
    }

    var found: ?Owner = null;
    for (view.program.module_infos) |module| {
        const candidate = findTypeOwner(allocator, view, module.name, target, depth + 1) orelse continue;
        if (found) |existing| {
            if (!std.mem.eql(u8, existing.module_name, candidate.module_name) or
                !std.mem.eql(u8, existing.name, candidate.name))
            {
                return null;
            }
        } else {
            found = candidate;
        }
    }
    return found;
}

fn findTypeOwner(
    allocator: std.mem.Allocator,
    view: View,
    module_name: []const u8,
    name: []const u8,
    depth: usize,
) ?Owner {
    if (depth > 8) return null;
    for (view.program.structs) |decl| {
        if (std.mem.eql(u8, decl.module_name, module_name) and std.mem.eql(u8, decl.name, name)) {
            return .{ .kind = .struct_decl, .module_name = module_name, .name = name };
        }
    }
    for (view.program.unions) |decl| {
        if (std.mem.eql(u8, decl.module_name, module_name) and std.mem.eql(u8, decl.name, name)) {
            return .{ .kind = .union_decl, .module_name = module_name, .name = name };
        }
    }
    for (view.program.enums) |decl| {
        if (std.mem.eql(u8, decl.module_name, module_name) and std.mem.eql(u8, decl.name, name)) {
            return .{ .kind = .enum_decl, .module_name = module_name, .name = name };
        }
    }
    for (view.program.protocols) |decl| {
        if (std.mem.eql(u8, decl.module_name, module_name) and std.mem.eql(u8, decl.name, name)) {
            return .{ .kind = .protocol_decl, .module_name = module_name, .name = name };
        }
    }
    if (findAlias(view.program, module_name, name)) |alias| {
        const target = resolveTypeOwner(allocator, view, module_name, alias.target, depth + 1) orelse
            return .{ .kind = .alias, .module_name = module_name, .name = name };
        return target;
    }
    return null;
}

fn visibleBinding(view: View, cursor: Cursor, name: []const u8) ?Binding {
    const current_function = enclosingFunction(view, cursor.offset) orelse return null;
    for (current_function.params) |param| {
        if (std.mem.eql(u8, param.name, name)) return .{
            .name = param.name,
            .type_name = param.type_name,
            .token_line = if (param.name_token.line > 0) param.name_token.line - 1 else 0,
            .token_start = if (param.name_token.column > 0) param.name_token.column - 1 else 0,
            .is_param = true,
        };
    }

    const current_stack = blockStackAt(std.heap.page_allocator, view.tokens, cursor.offset) catch return null;
    defer std.heap.page_allocator.free(current_stack);
    return findBindingInStmts(view, current_function.body, name, cursor.offset, current_stack);
}

fn findBindingInStmts(
    view: View,
    stmts: []const ast.Stmt,
    name: []const u8,
    cursor_offset: usize,
    current_stack: []const usize,
) ?Binding {
    for (stmts) |stmt| {
        switch (stmt) {
            .local => |local| {
                if (local.name_token.offset >= cursor_offset or !std.mem.eql(u8, local.name, name)) continue;
                const local_stack = blockStackAt(std.heap.page_allocator, view.tokens, local.name_token.offset) catch continue;
                defer std.heap.page_allocator.free(local_stack);
                if (!isPrefixStack(local_stack, current_stack)) continue;
                return .{
                    .name = local.name,
                    .type_name = local.type_name,
                    .init = local.init,
                    .token_line = if (local.name_token.line > 0) local.name_token.line - 1 else 0,
                    .token_start = if (local.name_token.column > 0) local.name_token.column - 1 else 0,
                    .is_param = false,
                };
            },
            .unchecked => |body| {
                if (findBindingInStmts(view, body, name, cursor_offset, current_stack)) |binding| return binding;
            },
            .@"if" => |if_stmt| {
                if (findBindingInStmts(view, if_stmt.then_body, name, cursor_offset, current_stack)) |binding| return binding;
                if (findBindingInStmts(view, if_stmt.else_body, name, cursor_offset, current_stack)) |binding| return binding;
            },
            .@"while" => |while_stmt| {
                if (findBindingInStmts(view, while_stmt.body, name, cursor_offset, current_stack)) |binding| return binding;
            },
            .@"for" => |for_stmt| {
                if (std.mem.eql(u8, for_stmt.name, name)) {
                    if (statementBodyRange(view.tokens, for_stmt.name_token.offset)) |range| {
                        if (cursor_offset > range.open and cursor_offset < range.close) {
                            return .{
                                .name = for_stmt.name,
                                .token_line = if (for_stmt.name_token.line > 0) for_stmt.name_token.line - 1 else 0,
                                .token_start = if (for_stmt.name_token.column > 0) for_stmt.name_token.column - 1 else 0,
                                .is_param = false,
                            };
                        }
                    }
                }
                if (findBindingInStmts(view, for_stmt.body, name, cursor_offset, current_stack)) |binding| return binding;
            },
            .@"switch" => |switch_stmt| {
                for (switch_stmt.cases) |case| {
                    if (findBindingInStmts(view, case.body, name, cursor_offset, current_stack)) |binding| return binding;
                }
                if (findBindingInStmts(view, switch_stmt.else_body, name, cursor_offset, current_stack)) |binding| return binding;
            },
            .using_alloc => |using_alloc| {
                if (findBindingInStmts(view, using_alloc.body, name, cursor_offset, current_stack)) |binding| return binding;
            },
            else => {},
        }
    }
    return null;
}

fn enclosingFunction(view: View, offset: usize) ?ast.Function {
    var best: ?ast.Function = null;
    var best_size: usize = std.math.maxInt(usize);
    for (view.program.functions) |function| {
        if (!std.mem.eql(u8, function.module_name, view.current_module)) continue;
        const range = functionRange(view.tokens, function) orelse continue;
        if (offset <= range.open or offset >= range.close) continue;
        const size = range.close - range.open;
        if (size < best_size) {
            best = function;
            best_size = size;
        }
    }
    return best;
}

const BraceRange = struct {
    open: usize,
    close: usize,
};

fn functionRange(tokens: []const lexer.Token, function: ast.Function) ?BraceRange {
    return statementBodyRange(tokens, function.name_token.offset);
}

fn statementBodyRange(tokens: []const lexer.Token, start_offset: usize) ?BraceRange {
    var start_index: ?usize = null;
    for (tokens, 0..) |token, index| {
        if (token.offset >= start_offset) {
            start_index = index;
            break;
        }
    }
    const initial = start_index orelse return null;
    var paren_depth: usize = 0;
    var bracket_depth: usize = 0;
    var open_index: ?usize = null;
    var index = initial;
    while (index < tokens.len) : (index += 1) {
        const token = tokens[index];
        switch (token.tag) {
            .l_paren => paren_depth += 1,
            .r_paren => if (paren_depth > 0) {
                paren_depth -= 1;
            },
            .l_bracket => bracket_depth += 1,
            .r_bracket => if (bracket_depth > 0) {
                bracket_depth -= 1;
            },
            .l_brace => {
                if (paren_depth == 0 and bracket_depth == 0) {
                    open_index = index;
                    break;
                }
            },
            .semicolon => if (paren_depth == 0 and bracket_depth == 0) return null,
            else => {},
        }
    }
    const open = open_index orelse return null;
    const close = matchingBrace(tokens, open) orelse return null;
    return .{ .open = tokens[open].offset, .close = tokens[close].end_offset };
}

fn matchingBrace(tokens: []const lexer.Token, open_index: usize) ?usize {
    var depth: usize = 0;
    var index = open_index;
    while (index < tokens.len) : (index += 1) {
        switch (tokens[index].tag) {
            .l_brace => depth += 1,
            .r_brace => {
                if (depth == 0) return null;
                depth -= 1;
                if (depth == 0) return index;
            },
            else => {},
        }
    }
    return null;
}

fn blockStackAt(
    allocator: std.mem.Allocator,
    tokens: []const lexer.Token,
    offset: usize,
) ![]usize {
    var stack: std.ArrayListUnmanaged(usize) = .empty;
    errdefer stack.deinit(allocator);
    for (tokens, 0..) |token, index| {
        if (token.offset >= offset) break;
        switch (token.tag) {
            .l_brace => try stack.append(allocator, index),
            .r_brace => if (stack.items.len != 0) {
                _ = stack.pop();
            },
            else => {},
        }
    }
    return try stack.toOwnedSlice(allocator);
}

fn isPrefixStack(prefix: []const usize, full: []const usize) bool {
    if (prefix.len > full.len) return false;
    for (prefix, full[0..prefix.len]) |left, right| {
        if (left != right) return false;
    }
    return true;
}

fn buildProbeSource(allocator: std.mem.Allocator, text: []const u8, cursor: Cursor) ![]u8 {
    if (cursor.character == 0) return try allocator.dupe(u8, text);
    const line_offset = lineStart(text, cursor.line);
    const absolute_character = @min(cursor.character, cursor.line_text.len);
    const absolute = line_offset + absolute_character;
    if (absolute == 0 or text[absolute - 1] != '.') return try allocator.dupe(u8, text);

    var out = try std.ArrayListUnmanaged(u8).initCapacity(allocator, text.len + 20);
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, text[0..absolute]);
    try out.appendSlice(allocator, "__cyna_completion__");
    var after = absolute;
    while (after < text.len and (text[after] == ' ' or text[after] == '\t' or text[after] == '\r')) after += 1;
    if (after == text.len or text[after] == '\n' or text[after] == '}') {
        try out.append(allocator, ';');
    }
    try out.appendSlice(allocator, text[absolute..]);
    return try out.toOwnedSlice(allocator);
}

fn cursorAt(text: []const u8, line: usize, character: usize) ?Cursor {
    const line_text = lineAt(text, line) orelse return null;
    const start = lineStart(text, line);
    const clamped = @min(character, line_text.len);
    var prefix_start = clamped;
    while (prefix_start > 0 and isWordChar(line_text[prefix_start - 1])) prefix_start -= 1;
    return .{
        .line = line,
        .character = clamped,
        .offset = start + clamped,
        .line_text = line_text,
        .prefix_start = prefix_start,
        .prefix = line_text[prefix_start..clamped],
        .qualifier = qualifierBeforeCursor(line_text, prefix_start),
    };
}

fn qualifierBeforeCursor(line_text: []const u8, prefix_start: usize) ?[]const u8 {
    var cursor = prefix_start;
    while (cursor > 0 and std.ascii.isWhitespace(line_text[cursor - 1])) cursor -= 1;
    if (cursor == 0 or line_text[cursor - 1] != '.') return null;
    var end = cursor - 1;
    var scan = end;
    while (scan > 0 and std.ascii.isWhitespace(line_text[scan - 1])) scan -= 1;
    end = scan;
    var start = scan;
    while (true) {
        var token_start = start;
        while (token_start > 0 and isWordChar(line_text[token_start - 1])) token_start -= 1;
        if (token_start == start) break;
        start = token_start;
        var dot = start;
        while (dot > 0 and std.ascii.isWhitespace(line_text[dot - 1])) dot -= 1;
        if (dot == 0 or line_text[dot - 1] != '.') break;
        start = dot - 1;
        while (start > 0 and std.ascii.isWhitespace(line_text[start - 1])) start -= 1;
    }
    if (start == end) return null;
    return std.mem.trim(u8, line_text[start..end], " \t");
}

fn isCommentLine(line_text: []const u8) bool {
    const trimmed = std.mem.trimStart(u8, line_text, " \t");
    return std.mem.startsWith(u8, trimmed, "//");
}

fn isStringAt(text: []const u8, offset: usize) bool {
    const tokens = lexer.lexAll(std.heap.page_allocator, text) catch return false;
    defer std.heap.page_allocator.free(tokens);
    for (tokens) |token| {
        if (offset < token.offset or offset > token.end_offset) continue;
        return switch (token.tag) {
            .string_lit, .interpolated_string_lit => true,
            else => false,
        };
    }
    return false;
}

fn lineStart(text: []const u8, target_line: usize) usize {
    if (target_line == 0) return 0;
    var line: usize = 0;
    var index: usize = 0;
    while (index < text.len and line < target_line) : (index += 1) {
        if (text[index] == '\n') line += 1;
    }
    return index;
}

fn lineEnd(text: []const u8, target_line: usize) usize {
    const start = lineStart(text, target_line);
    return std.mem.indexOfScalarPos(u8, text, start, '\n') orelse text.len;
}

fn lineAt(text: []const u8, target_line: usize) ?[]const u8 {
    const start = lineStart(text, target_line);
    if (start > text.len) return null;
    const end = lineEnd(text, target_line);
    return std.mem.trimEnd(u8, text[start..end], "\r");
}

fn isWordChar(ch: u8) bool {
    return std.ascii.isAlphanumeric(ch) or ch == '_';
}

fn sourceForModule(loaded: loader.LoadedProgram, module_name: []const u8) ?[]const u8 {
    for (loaded.module_names, loaded.sources) |name, source| {
        if (std.mem.eql(u8, name, module_name)) return source;
    }
    return null;
}

fn tokensForModule(loaded: loader.LoadedProgram, module_name: []const u8) ?[]const lexer.Token {
    for (loaded.module_names, loaded.tokens) |name, tokens| {
        if (std.mem.eql(u8, name, module_name)) return tokens;
    }
    return null;
}

fn viewSourceForModule(view: View, module_name: []const u8) ?[]const u8 {
    for (view.module_names, view.module_sources) |name, source| {
        if (std.mem.eql(u8, name, module_name)) return source;
    }
    if (std.mem.eql(u8, module_name, view.current_module)) return view.source;
    return null;
}

fn moduleInfo(program: ast.Program, module_name: []const u8) ?ast.ModuleInfo {
    for (program.module_infos) |info| {
        if (std.mem.eql(u8, info.name, module_name)) return info;
    }
    return null;
}

fn resolveImportedModule(imports: []const ast.ImportDecl, name: []const u8) ?[]const u8 {
    for (imports) |decl| {
        if (decl.items.len != 0) continue;
        const local_name = decl.local_name orelse lastPathSegment(decl.path);
        if (std.mem.eql(u8, local_name, name)) return decl.path;
        if (std.mem.eql(u8, decl.path, name)) return decl.path;
    }
    return null;
}

fn lastPathSegment(path: []const u8) []const u8 {
    const idx = std.mem.lastIndexOfScalar(u8, path, '.') orelse return path;
    return path[idx + 1 ..];
}

fn sameOwner(module_name: []const u8, name: []const u8, owner: Owner) bool {
    return std.mem.eql(u8, module_name, owner.module_name) and std.mem.eql(u8, name, owner.name);
}

fn findAlias(program: ast.Program, module_name: []const u8, name: []const u8) ?ast.TypeAlias {
    for (program.aliases) |decl| {
        if (std.mem.eql(u8, decl.module_name, module_name) and std.mem.eql(u8, decl.name, name)) return decl;
    }
    return null;
}

fn typeMatchesOwner(ty: ast.TypeName, owner: Owner) bool {
    if (ty.module_name) |module_name| {
        if (!std.mem.eql(u8, module_name, owner.module_name)) return false;
    }
    const name = baseTypeName(ty.name) orelse return false;
    return std.mem.eql(u8, name, owner.name);
}

fn baseTypeName(spelling: []const u8) ?[]const u8 {
    var text = std.mem.trim(u8, spelling, " \t\r\n");
    if (text.len == 0) return null;
    while (text.len > 0) {
        switch (text[0]) {
            '?', '&', '*' => text = std.mem.trimStart(u8, text[1..], " \t"),
            else => break,
        }
    }
    if (std.mem.startsWith(u8, text, "const ")) text = text["const ".len..];
    if (std.mem.startsWith(u8, text, "volatile ")) text = text["volatile ".len..];
    if (std.mem.startsWith(u8, text, "owned ")) text = text["owned ".len..];

    var end: usize = 0;
    while (end < text.len and (isWordChar(text[end]) or text[end] == '.')) end += 1;
    if (end == 0) return null;
    var candidate = text[0..end];
    if (std.mem.lastIndexOfScalar(u8, candidate, '.')) |dot| candidate = candidate[dot + 1 ..];
    if (candidate.len == 0) return null;
    return candidate;
}

fn factTypeAt(view: View, line: usize, start: usize) ?[]const u8 {
    for (view.hover_facts) |fact| {
        if (fact.line != line or fact.start != start) continue;
        return typeFromFactMarkdown(fact.markdown);
    }
    return null;
}

fn typeFromFactMarkdown(markdown: []const u8) ?[]const u8 {
    const header = "```cyna\n";
    if (!std.mem.startsWith(u8, markdown, header)) return null;
    const content_start = header.len;
    const content_end = std.mem.indexOfPos(u8, markdown, content_start, "\n") orelse return null;
    const line = markdown[content_start..content_end];
    const colon = std.mem.indexOfScalar(u8, line, ':') orelse return null;
    return std.mem.trim(u8, line[colon + 1 ..], " \t");
}

fn bindingDetail(
    allocator: std.mem.Allocator,
    name: []const u8,
    type_name: ?ast.TypeName,
    is_param: bool,
) ![]u8 {
    if (type_name) |ty| {
        const type_text = try typeNameAlloc(allocator, ty);
        defer allocator.free(type_text);
        return try std.fmt.allocPrint(allocator, "{s}: {s}", .{ name, type_text });
    }
    return try std.fmt.allocPrint(allocator, "{s}{s}", .{ if (is_param) "param " else "", name });
}

fn localDetail(allocator: std.mem.Allocator, view: View, local: ast.Local) ![]u8 {
    if (local.type_name) |ty| {
        const type_text = try typeNameAlloc(allocator, ty);
        defer allocator.free(type_text);
        return try std.fmt.allocPrint(allocator, "{s} {s}: {s}", .{
            if (local.is_mutable) "var" else "const",
            local.name,
            type_text,
        });
    }
    if (factTypeAt(view, if (local.name_token.line > 0) local.name_token.line - 1 else 0, if (local.name_token.column > 0) local.name_token.column - 1 else 0)) |spelling| {
        return try std.fmt.allocPrint(allocator, "{s} {s}: {s}", .{
            if (local.is_mutable) "var" else "const",
            local.name,
            spelling,
        });
    }
    return try std.fmt.allocPrint(allocator, "{s} {s}", .{
        if (local.is_mutable) "var" else "const",
        local.name,
    });
}

fn globalDetail(allocator: std.mem.Allocator, decl: ast.Global) ![]u8 {
    if (decl.type_name) |ty| {
        const type_text = try typeNameAlloc(allocator, ty);
        defer allocator.free(type_text);
        return try std.fmt.allocPrint(allocator, "{s} {s}: {s}", .{
            if (decl.is_mutable) "var" else "const",
            decl.name,
            type_text,
        });
    }
    return try std.fmt.allocPrint(allocator, "{s} {s}", .{
        if (decl.is_mutable) "var" else "const",
        decl.name,
    });
}

fn functionDetail(allocator: std.mem.Allocator, function: ast.Function) ![]u8 {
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

fn protocolMethodDetail(allocator: std.mem.Allocator, method: ast.ProtocolMethod) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.print(allocator, "fn {s}(", .{method.name});
    for (method.params, 0..) |param, index| {
        if (index != 0) try out.appendSlice(allocator, ", ");
        try out.print(allocator, "{s}: ", .{param.name});
        try appendTypeName(allocator, &out, param.type_name);
    }
    try out.append(allocator, ')');
    if (method.return_type) |return_type| {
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
        return;
    }
    if (ty.is_ref) try out.append(allocator, '&');
    if (ty.is_optional) try out.append(allocator, '?');
    if (ty.is_slice) try out.appendSlice(allocator, "[]");
    if (ty.array_len) |len| try out.print(allocator, "[{}]", .{len});
    if (ty.module_name) |module_name| {
        try out.appendSlice(allocator, module_name);
        try out.append(allocator, '.');
    }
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

fn renderDoc(
    allocator: std.mem.Allocator,
    source: []const u8,
    span: ?doc_comments.Span,
) !?[]u8 {
    const value = span orelse return null;
    return doc_comments.render(allocator, source, value) catch null;
}

fn keywordListJson(allocator: std.mem.Allocator) ![]u8 {
    var payload: std.ArrayListUnmanaged(u8) = .empty;
    errdefer payload.deinit(allocator);
    try payload.append(allocator, '[');
    var sink = CandidateSink{ .allocator = allocator, .payload = &payload };
    defer sink.deinit();
    for (keywords) |keyword| try sink.add(keyword, CompletionKind.keyword, null, null, 9);
    try payload.append(allocator, ']');
    return try payload.toOwnedSlice(allocator);
}
