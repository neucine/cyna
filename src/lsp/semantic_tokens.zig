const std = @import("std");
const analysis = @import("analysis.zig");
const ast = @import("../compiler/parser/ast.zig");
const compiler_diagnostics = @import("../compiler/diagnostics.zig");
const identity = @import("../compiler/sema/identity.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const parser = @import("../compiler/parser/parser.zig");
const presentation = @import("presentation.zig");
const sema = @import("../compiler/sema/sema.zig");

pub const token_types_json =
    "[\"namespace\",\"type\",\"struct\",\"enum\",\"interface\",\"typeParameter\",\"parameter\",\"variable\",\"property\",\"enumMember\",\"function\",\"method\",\"keyword\",\"string\",\"number\",\"operator\"]";
pub const token_modifiers_json = "[\"declaration\",\"readonly\"]";

const TokenType = struct {
    const namespace = 0;
    const type_kind = 1;
    const struct_kind = 2;
    const enum_kind = 3;
    const interface_kind = 4;
    const type_parameter = 5;
    const parameter = 6;
    const variable = 7;
    const property = 8;
    const enum_member = 9;
    const function = 10;
    const method = 11;
    const keyword = 12;
    const string = 13;
    const number = 14;
};

const Modifier = struct {
    const declaration: u32 = 1;
    const readonly: u32 = 2;
};

const Classification = struct {
    token_type: u32,
    modifiers: u32 = 0,
};

const EmittedToken = struct {
    line: usize,
    start: usize,
    length: usize,
    token_type: u32,
    modifiers: u32,
};

pub fn json(
    allocator: std.mem.Allocator,
    text: []const u8,
    program: ast.Program,
    snapshot: ?*const analysis.Snapshot,
) ![]u8 {
    var token_kinds = std.AutoHashMapUnmanaged(usize, Classification){};
    defer token_kinds.deinit(allocator);
    try collectProgramTokens(allocator, &token_kinds, program);

    var declaration_kinds = std.StringHashMapUnmanaged(Classification){};
    defer deinitDeclarationKinds(allocator, &declaration_kinds);
    const declaration_program = if (snapshot) |value|
        if (value.loaded) |loaded| loaded.program else program
    else
        program;
    try collectDeclarationKinds(allocator, &declaration_kinds, declaration_program);

    if (snapshot) |value| {
        try applySemanticFacts(
            allocator,
            &token_kinds,
            &declaration_kinds,
            value,
            program.tokens,
        );
    }

    return buildJson(allocator, text, program.tokens, &token_kinds);
}

pub fn jsonForText(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
) ![]u8 {
    const tokens = lexer.lexAll(allocator, text) catch return try allocator.dupe(u8, "{\"data\":[]}");
    defer allocator.free(tokens);

    var diagnostic_context = compiler_diagnostics.Context.discarded();
    var program = parser.parseWithDiagnostics(allocator, path, text, tokens, &diagnostic_context) catch
        return try lexicalJson(allocator, text, tokens);
    defer program.deinit(allocator);
    return json(allocator, text, program, null);
}

fn lexicalJson(allocator: std.mem.Allocator, text: []const u8, tokens: []const lexer.Token) ![]u8 {
    var token_kinds = std.AutoHashMapUnmanaged(usize, Classification){};
    defer token_kinds.deinit(allocator);
    return buildJson(allocator, text, tokens, &token_kinds);
}

fn collectProgramTokens(
    allocator: std.mem.Allocator,
    token_kinds: *std.AutoHashMapUnmanaged(usize, Classification),
    program: ast.Program,
) !void {
    for (program.aliases) |decl| {
        try addDeclarationToken(allocator, token_kinds, decl.name_token, .{ .token_type = TokenType.type_kind });
        for (decl.type_params) |param| {
            try addDeclarationToken(allocator, token_kinds, param.name_token, .{ .token_type = TokenType.type_parameter });
        }
    }
    for (program.globals) |decl| {
        try addDeclarationToken(allocator, token_kinds, decl.name_token, .{
            .token_type = TokenType.variable,
            .modifiers = if (decl.is_mutable) 0 else Modifier.readonly,
        });
    }
    for (program.asm_consts) |decl| {
        try addDeclarationToken(allocator, token_kinds, decl.name_token, .{
            .token_type = TokenType.variable,
            .modifiers = Modifier.readonly,
        });
    }
    for (program.enums) |decl| {
        try addDeclarationToken(allocator, token_kinds, decl.name_token, .{ .token_type = TokenType.enum_kind });
        for (decl.cases) |case_decl| {
            try addDeclarationToken(allocator, token_kinds, case_decl.name_token, .{ .token_type = TokenType.enum_member });
        }
    }
    for (program.unions) |decl| {
        try addDeclarationToken(allocator, token_kinds, decl.name_token, .{ .token_type = TokenType.struct_kind });
        for (decl.fields) |field| {
            try addDeclarationToken(allocator, token_kinds, field.name_token, .{ .token_type = TokenType.property });
        }
    }
    for (program.protocols) |decl| {
        try addDeclarationToken(allocator, token_kinds, decl.name_token, .{ .token_type = TokenType.interface_kind });
        for (decl.associated_types) |associated| {
            try addDeclarationToken(allocator, token_kinds, associated.name_token, .{ .token_type = TokenType.type_kind });
        }
        for (decl.methods) |method| {
            try addDeclarationToken(allocator, token_kinds, method.name_token, .{ .token_type = TokenType.method });
            for (method.params) |param| {
                try addDeclarationToken(allocator, token_kinds, param.name_token, .{ .token_type = TokenType.parameter });
            }
        }
    }
    for (program.structs) |decl| {
        try addDeclarationToken(allocator, token_kinds, decl.name_token, .{ .token_type = TokenType.struct_kind });
        for (decl.type_params) |param| {
            try addDeclarationToken(allocator, token_kinds, param.name_token, .{ .token_type = TokenType.type_parameter });
        }
        for (decl.fields) |field| {
            try addDeclarationToken(allocator, token_kinds, field.name_token, .{ .token_type = TokenType.property });
        }
        for (decl.methods) |method| {
            try addFunctionTokens(allocator, token_kinds, method);
        }
    }
    for (program.impls) |decl| {
        for (decl.methods) |method| {
            try addFunctionTokens(allocator, token_kinds, method);
        }
    }
    for (program.functions) |function| {
        try addFunctionTokens(allocator, token_kinds, function);
    }
}

fn addFunctionTokens(
    allocator: std.mem.Allocator,
    token_kinds: *std.AutoHashMapUnmanaged(usize, Classification),
    function: ast.Function,
) !void {
    try addDeclarationToken(allocator, token_kinds, function.name_token, .{ .token_type = TokenType.function });
    for (function.type_params) |param| {
        try addDeclarationToken(allocator, token_kinds, param.name_token, .{ .token_type = TokenType.type_parameter });
    }
    for (function.params) |param| {
        try addDeclarationToken(allocator, token_kinds, param.name_token, .{ .token_type = TokenType.parameter });
    }
}

fn addDeclarationToken(
    allocator: std.mem.Allocator,
    token_kinds: *std.AutoHashMapUnmanaged(usize, Classification),
    token: lexer.Token,
    classification: Classification,
) !void {
    if (token.tag == .eof) return;
    var value = classification;
    value.modifiers |= Modifier.declaration;
    try token_kinds.put(allocator, token.offset, value);
}

const DeclarationKey = struct {
    module_name: []const u8,
    owner: ?[]const u8,
    name: []const u8,
};

fn collectDeclarationKinds(
    allocator: std.mem.Allocator,
    declarations: *std.StringHashMapUnmanaged(Classification),
    program: ast.Program,
) !void {
    for (program.aliases) |decl| {
        try putDeclarationKind(allocator, declarations, .{
            .module_name = decl.module_name,
            .owner = null,
            .name = decl.name,
        }, .{ .token_type = TokenType.type_kind });
    }
    for (program.globals) |decl| {
        try putDeclarationKind(allocator, declarations, .{
            .module_name = decl.module_name,
            .owner = decl.owner,
            .name = decl.name,
        }, .{
            .token_type = TokenType.variable,
            .modifiers = if (decl.is_mutable) 0 else Modifier.readonly,
        });
    }
    for (program.asm_consts) |decl| {
        try putDeclarationKind(allocator, declarations, .{
            .module_name = decl.module_name,
            .owner = null,
            .name = decl.name,
        }, .{
            .token_type = TokenType.variable,
            .modifiers = Modifier.readonly,
        });
    }
    for (program.enums) |decl| {
        try putDeclarationKind(allocator, declarations, .{
            .module_name = decl.module_name,
            .owner = null,
            .name = decl.name,
        }, .{ .token_type = TokenType.enum_kind });
        for (decl.cases) |case_decl| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = decl.module_name,
                .owner = decl.name,
                .name = case_decl.name,
            }, .{ .token_type = TokenType.enum_member });
        }
    }
    for (program.unions) |decl| {
        try putDeclarationKind(allocator, declarations, .{
            .module_name = decl.module_name,
            .owner = null,
            .name = decl.name,
        }, .{ .token_type = TokenType.struct_kind });
        for (decl.fields) |field| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = decl.module_name,
                .owner = decl.name,
                .name = field.name,
            }, .{ .token_type = TokenType.property });
        }
    }
    for (program.protocols) |decl| {
        try putDeclarationKind(allocator, declarations, .{
            .module_name = decl.module_name,
            .owner = null,
            .name = decl.name,
        }, .{ .token_type = TokenType.interface_kind });
        for (decl.associated_types) |associated| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = decl.module_name,
                .owner = decl.name,
                .name = associated.name,
            }, .{ .token_type = TokenType.type_kind });
        }
        for (decl.methods) |method| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = decl.module_name,
                .owner = decl.name,
                .name = method.name,
            }, .{ .token_type = TokenType.method });
        }
    }
    for (program.structs) |decl| {
        try putDeclarationKind(allocator, declarations, .{
            .module_name = decl.module_name,
            .owner = null,
            .name = decl.name,
        }, .{ .token_type = TokenType.struct_kind });
        for (decl.type_params) |param| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = decl.module_name,
                .owner = decl.name,
                .name = param.name,
            }, .{ .token_type = TokenType.type_parameter });
        }
        for (decl.fields) |field| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = decl.module_name,
                .owner = decl.name,
                .name = field.name,
            }, .{ .token_type = TokenType.property });
        }
        for (decl.methods) |method| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = method.module_name,
                .owner = method.owner orelse decl.name,
                .name = method.name,
            }, .{ .token_type = TokenType.method });
        }
    }
    for (program.functions) |function| {
        try putDeclarationKind(allocator, declarations, .{
            .module_name = function.module_name,
            .owner = function.owner,
            .name = function.name,
        }, .{ .token_type = TokenType.function });
        for (function.type_params) |param| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = function.module_name,
                .owner = function.owner,
                .name = param.name,
            }, .{ .token_type = TokenType.type_parameter });
        }
    }
    for (program.impls) |decl| {
        for (decl.methods) |method| {
            try putDeclarationKind(allocator, declarations, .{
                .module_name = method.module_name,
                .owner = method.owner orelse decl.method_owner,
                .name = method.name,
            }, .{ .token_type = TokenType.method });
        }
    }
}

fn putDeclarationKind(
    allocator: std.mem.Allocator,
    declarations: *std.StringHashMapUnmanaged(Classification),
    key: DeclarationKey,
    classification: Classification,
) !void {
    const owned_key = try std.fmt.allocPrint(allocator, "{s}\x1f{s}\x1f{s}", .{
        key.module_name,
        key.owner orelse "",
        key.name,
    });
    const result = try declarations.getOrPut(allocator, owned_key);
    if (result.found_existing) {
        allocator.free(owned_key);
        return;
    }
    result.key_ptr.* = owned_key;
    result.value_ptr.* = classification;
}

fn deinitDeclarationKinds(
    allocator: std.mem.Allocator,
    declarations: *std.StringHashMapUnmanaged(Classification),
) void {
    var iterator = declarations.iterator();
    while (iterator.next()) |entry| allocator.free(entry.key_ptr.*);
    declarations.deinit(allocator);
}

fn applySemanticFacts(
    allocator: std.mem.Allocator,
    token_kinds: *std.AutoHashMapUnmanaged(usize, Classification),
    declaration_kinds: *const std.StringHashMapUnmanaged(Classification),
    snapshot: *const analysis.Snapshot,
    tokens: []const lexer.Token,
) !void {
    const current_module = snapshot.current_module_name orelse return;
    var binding_kinds = std.AutoHashMapUnmanaged(identity.BindingId, Classification){};
    defer binding_kinds.deinit(allocator);

    for (snapshot.symbol_facts) |fact| {
        if (!fact.is_declaration) continue;
        if (!std.mem.eql(u8, fact.module_name, current_module)) continue;
        const token = tokenForFact(tokens, fact) orelse continue;

        switch (fact.symbol) {
            .binding => |binding| {
                var classification: Classification = token_kinds.get(token.offset) orelse .{
                    .token_type = TokenType.variable,
                    .modifiers = if (isConstBinding(tokens, token)) @as(u32, Modifier.readonly) else @as(u32, 0),
                };
                classification.modifiers |= Modifier.declaration;
                try token_kinds.put(allocator, token.offset, classification);
                classification.modifiers &= ~Modifier.declaration;
                try binding_kinds.put(allocator, binding, classification);
            },
            .field => try token_kinds.put(allocator, token.offset, .{
                .token_type = TokenType.property,
                .modifiers = Modifier.declaration,
            }),
            .enum_case, .union_case => try token_kinds.put(allocator, token.offset, .{
                .token_type = TokenType.enum_member,
                .modifiers = Modifier.declaration,
            }),
            .declaration => |declaration| {
                if (declarationClassification(allocator, declaration_kinds, declaration)) |classification| {
                    var declared = classification;
                    declared.modifiers |= Modifier.declaration;
                    try token_kinds.put(allocator, token.offset, declared);
                } else if (token.tag == .identifier) {
                    try token_kinds.put(allocator, token.offset, .{
                        .token_type = TokenType.variable,
                        .modifiers = Modifier.declaration,
                    });
                }
            },
        }
    }

    for (snapshot.symbol_facts) |fact| {
        if (fact.is_declaration) continue;
        if (!std.mem.eql(u8, fact.module_name, current_module)) continue;
        const token = tokenForFact(tokens, fact) orelse continue;

        switch (fact.symbol) {
            .binding => |binding| {
                const classification: Classification = binding_kinds.get(binding) orelse .{ .token_type = TokenType.variable };
                try token_kinds.put(allocator, token.offset, classification);
            },
            .field => try token_kinds.put(allocator, token.offset, .{ .token_type = TokenType.property }),
            .enum_case, .union_case => try token_kinds.put(allocator, token.offset, .{ .token_type = TokenType.enum_member }),
            .declaration => |declaration| {
                if (declarationClassification(allocator, declaration_kinds, declaration)) |classification| {
                    try token_kinds.put(allocator, token.offset, classification);
                }
            },
        }
    }
}

fn declarationClassification(
    allocator: std.mem.Allocator,
    declarations: *const std.StringHashMapUnmanaged(Classification),
    declaration: sema.DeclarationSymbol,
) ?Classification {
    const key = std.fmt.allocPrint(allocator, "{s}\x1f{s}\x1f{s}", .{
        declaration.module_name,
        declaration.owner orelse "",
        declaration.name,
    }) catch return null;
    defer allocator.free(key);
    return declarations.get(key);
}

fn tokenForFact(tokens: []const lexer.Token, fact: sema.SemanticSymbolFact) ?lexer.Token {
    for (tokens) |token| {
        if (token.tag == .eof) continue;
        if (token.line == fact.line + 1 and token.column == fact.start + 1) return token;
    }
    return null;
}

fn isConstBinding(tokens: []const lexer.Token, target: lexer.Token) bool {
    var previous: ?lexer.Token = null;
    for (tokens) |token| {
        if (token.offset >= target.offset) break;
        if (token.tag != .eof) previous = token;
    }
    const token = previous orelse return false;
    return token.tag == .keyword_const;
}

fn buildJson(
    allocator: std.mem.Allocator,
    text: []const u8,
    tokens: []const lexer.Token,
    token_kinds: *const std.AutoHashMapUnmanaged(usize, Classification),
) ![]u8 {
    var emitted: std.ArrayListUnmanaged(EmittedToken) = .empty;
    defer emitted.deinit(allocator);

    for (tokens) |token| {
        if (token.tag == .eof) continue;
        const classification = token_kinds.get(token.offset) orelse intrinsicClassification(token.tag) orelse continue;
        const start = presentation.positionAt(text, token.offset) orelse continue;
        const end = presentation.positionAt(text, token.end_offset) orelse continue;
        if (start.line != end.line or end.character <= start.character) continue;
        try emitted.append(allocator, .{
            .line = start.line,
            .start = start.character,
            .length = end.character - start.character,
            .token_type = classification.token_type,
            .modifiers = classification.modifiers,
        });
    }

    std.mem.sort(EmittedToken, emitted.items, {}, lessThanToken);

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"data\":[");
    var previous_line: usize = 0;
    var previous_start: usize = 0;
    for (emitted.items, 0..) |token, index| {
        if (index != 0) try out.append(allocator, ',');
        const delta_line = token.line - previous_line;
        const delta_start = if (delta_line == 0) token.start - previous_start else token.start;
        try out.print(allocator, "{},{},{},{},{}", .{
            delta_line,
            delta_start,
            token.length,
            token.token_type,
            token.modifiers,
        });
        previous_line = token.line;
        previous_start = token.start;
    }
    try out.appendSlice(allocator, "]}");
    return out.toOwnedSlice(allocator);
}

fn lessThanToken(_: void, a: EmittedToken, b: EmittedToken) bool {
    if (a.line != b.line) return a.line < b.line;
    return a.start < b.start;
}

fn intrinsicClassification(tag: lexer.TokenTag) ?Classification {
    return switch (tag) {
        .keyword_import,
        .keyword_module,
        .keyword_const,
        .keyword_var,
        .keyword_fn,
        .keyword_return,
        .keyword_unreachable,
        .keyword_yield,
        .keyword_if,
        .keyword_else,
        .keyword_while,
        .keyword_for,
        .keyword_continue,
        .keyword_break,
        .keyword_in,
        .keyword_switch,
        .keyword_case,
        .keyword_struct,
        .keyword_packed,
        .keyword_enum,
        .keyword_flags,
        .keyword_union,
        .keyword_protocol,
        .keyword_impl,
        .keyword_pub,
        .keyword_extern,
        .keyword_export,
        .keyword_test,
        .keyword_type,
        .keyword_comptime,
        .keyword_try,
        .keyword_catch,
        .keyword_defer,
        .keyword_drop,
        .keyword_new,
        .keyword_unchecked,
        .keyword_using,
        .keyword_alloc,
        .keyword_scoped,
        .keyword_asm,
        .keyword_none,
        .keyword_is,
        .keyword_as,
        .keyword_and,
        .keyword_or,
        .keyword_not,
        .keyword_true,
        .keyword_false,
        => .{ .token_type = TokenType.keyword },
        .int_lit, .float_lit => .{ .token_type = TokenType.number },
        .rune_lit, .string_lit, .interpolated_string_lit => .{ .token_type = TokenType.string },
        else => null,
    };
}
