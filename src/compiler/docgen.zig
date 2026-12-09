const std = @import("std");
const ast = @import("parser/ast.zig");
const doc_comments = @import("doc_comments.zig");

pub const Options = struct {
    include_private: bool = false,
};

/// Render one module as a Markdown section. Declarations from imported modules
/// are ignored, even when the loaded program contains them.
pub fn renderModule(
    allocator: std.mem.Allocator,
    program: ast.Program,
    display_name: []const u8,
    module_name: []const u8,
    source: []const u8,
    module_doc: ?doc_comments.Span,
    options: Options,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);

    try out.print(allocator, "## `{s}`\n\n", .{display_name});
    if (module_doc) |span| try appendDoc(&out, allocator, source, span);

    const aliases = try sortedByNameToken(ast.TypeAlias, allocator, program.aliases);
    defer allocator.free(aliases);
    const structs = try sortedByNameToken(ast.StructDecl, allocator, program.structs);
    defer allocator.free(structs);
    const enums = try sortedByNameToken(ast.EnumDecl, allocator, program.enums);
    defer allocator.free(enums);
    const unions = try sortedByNameToken(ast.UnionDecl, allocator, program.unions);
    defer allocator.free(unions);
    const protocols = try sortedByNameToken(ast.ProtocolDecl, allocator, program.protocols);
    defer allocator.free(protocols);
    const functions = try sortedByNameToken(ast.Function, allocator, program.functions);
    defer allocator.free(functions);
    const globals = try sortedByNameToken(ast.Global, allocator, program.globals);
    defer allocator.free(globals);

    const type_count = countTypes(program, module_name, options) + countProtocols(program, module_name, options);
    if (type_count != 0) {
        try out.appendSlice(allocator, "### Types\n\n");
        for (aliases) |decl| {
            if (!belongsToModule(decl.module_name, module_name)) continue;
            if (!includePublic(decl.is_pub, options)) continue;
            try appendTypeAlias(&out, allocator, source, decl);
        }
        for (structs) |decl| {
            if (!belongsToModule(decl.module_name, module_name)) continue;
            if (!includePublic(decl.is_pub, options)) continue;
            try appendStruct(&out, allocator, source, decl, options);
        }
        for (enums) |decl| {
            if (!belongsToModule(decl.module_name, module_name)) continue;
            if (!includePublic(decl.is_pub, options)) continue;
            try appendEnum(&out, allocator, source, decl);
        }
        for (unions) |decl| {
            if (!belongsToModule(decl.module_name, module_name)) continue;
            if (!includePublic(decl.is_pub, options)) continue;
            try appendUnion(&out, allocator, source, decl);
        }
        for (protocols) |decl| {
            if (!belongsToModule(decl.module_name, module_name)) continue;
            if (!includePublic(decl.is_pub, options)) continue;
            try appendProtocol(&out, allocator, source, decl);
        }
    }

    var function_count: usize = 0;
    for (functions) |decl| {
        if (!belongsToModule(decl.module_name, module_name)) continue;
        if (decl.owner != null) continue;
        if (!includePublic(decl.is_pub, options)) continue;
        if (function_count == 0) try out.appendSlice(allocator, "### Functions\n\n");
        function_count += 1;
        try appendFunction(&out, allocator, source, decl, null);
    }

    var global_count: usize = 0;
    for (globals) |decl| {
        if (!belongsToModule(decl.module_name, module_name)) continue;
        if (!includePublic(decl.is_pub, options)) continue;
        if (global_count == 0) try out.appendSlice(allocator, "### Globals\n\n");
        global_count += 1;
        try appendGlobal(&out, allocator, source, decl);
    }

    if (type_count == 0 and function_count == 0 and global_count == 0) {
        try out.appendSlice(allocator, "No public declarations.\n\n");
    }

    return try out.toOwnedSlice(allocator);
}

fn sortedByNameToken(comptime T: type, allocator: std.mem.Allocator, items: []const T) ![]T {
    const sorted = try allocator.dupe(T, items);
    std.mem.sort(T, sorted, {}, comptime struct {
        fn less(_: void, left: T, right: T) bool {
            return left.name_token.offset < right.name_token.offset;
        }
    }.less);
    return sorted;
}

pub fn renderTypeName(allocator: std.mem.Allocator, ty: ast.TypeName) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try appendTypeName(&out, allocator, ty);
    return try out.toOwnedSlice(allocator);
}

fn countTypes(program: ast.Program, module_name: []const u8, options: Options) usize {
    var count: usize = 0;
    for (program.aliases) |decl| {
        if (belongsToModule(decl.module_name, module_name) and includePublic(decl.is_pub, options)) count += 1;
    }
    for (program.structs) |decl| {
        if (belongsToModule(decl.module_name, module_name) and includePublic(decl.is_pub, options)) count += 1;
    }
    for (program.enums) |decl| {
        if (belongsToModule(decl.module_name, module_name) and includePublic(decl.is_pub, options)) count += 1;
    }
    for (program.unions) |decl| {
        if (belongsToModule(decl.module_name, module_name) and includePublic(decl.is_pub, options)) count += 1;
    }
    return count;
}

fn countProtocols(program: ast.Program, module_name: []const u8, options: Options) usize {
    var count: usize = 0;
    for (program.protocols) |decl| {
        if (belongsToModule(decl.module_name, module_name) and includePublic(decl.is_pub, options)) count += 1;
    }
    return count;
}

fn belongsToModule(actual: []const u8, expected: []const u8) bool {
    return std.mem.eql(u8, actual, expected);
}

fn includePublic(is_pub: bool, options: Options) bool {
    return is_pub or options.include_private;
}

fn appendTypeAlias(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    decl: ast.TypeAlias,
) !void {
    try out.print(allocator, "#### `{s}`\n\n", .{decl.name});
    var name: std.ArrayListUnmanaged(u8) = .empty;
    defer name.deinit(allocator);
    try name.appendSlice(allocator, decl.name);
    try appendGenericParams(&name, allocator, decl.type_params);
    const target = try renderTypeName(allocator, decl.target);
    defer allocator.free(target);
    try out.print(allocator, "```cyna\n{s}type {s} = {s};\n```\n\n", .{
        if (decl.is_distinct) "distinct " else "",
        name.items,
        target,
    });
    if (decl.doc) |span| try appendDoc(out, allocator, source, span);
}

fn appendStruct(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    decl: ast.StructDecl,
    options: Options,
) !void {
    try out.print(allocator, "#### `{s}`\n\n", .{decl.name});
    var signature: std.ArrayListUnmanaged(u8) = .empty;
    defer signature.deinit(allocator);
    if (decl.is_pub) try signature.appendSlice(allocator, "pub ");
    switch (decl.layout) {
        .normal => {},
        .c => try signature.appendSlice(allocator, "c "),
        .@"packed" => try signature.appendSlice(allocator, "packed "),
    }
    try signature.print(allocator, "struct {s}", .{decl.name});
    try appendGenericParams(&signature, allocator, decl.type_params);
    try out.print(allocator, "```cyna\n{s}\n```\n\n", .{signature.items});
    if (decl.doc) |span| try appendDoc(out, allocator, source, span);

    const fields = try sortedByNameToken(ast.FieldDecl, allocator, decl.fields);
    defer allocator.free(fields);
    var field_count: usize = 0;
    for (fields) |field| {
        if (!includePublic(field.is_pub, options)) continue;
        if (field_count == 0) try out.appendSlice(allocator, "**Fields**\n\n");
        field_count += 1;
        const ty = try renderTypeName(allocator, field.type_name);
        defer allocator.free(ty);
        try out.print(allocator, "- `{s}{s}: {s}`\n", .{ if (field.is_pub) "pub " else "", field.name, ty });
        if (field.doc) |span| {
            const doc = try doc_comments.render(allocator, source, span);
            defer allocator.free(doc);
            if (doc.len != 0) try out.print(allocator, "  {s}\n", .{doc});
        }
    }
    if (field_count != 0) try out.append(allocator, '\n');

    const methods = try sortedByNameToken(ast.Function, allocator, decl.methods);
    defer allocator.free(methods);
    var method_count: usize = 0;
    for (methods) |method| {
        if (!includePublic(method.is_pub, options)) continue;
        if (method_count == 0) try out.appendSlice(allocator, "**Methods**\n\n");
        method_count += 1;
        try appendFunction(out, allocator, source, method, decl.name);
    }
}

fn appendEnum(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    decl: ast.EnumDecl,
) !void {
    try out.print(allocator, "#### `{s}`\n\n", .{decl.name});
    const keyword = if (decl.layout == .flags) "flags" else "enum";
    if (decl.repr_name) |repr| {
        try out.print(allocator, "```cyna\n{s}{s} {s}: {s}\n```\n\n", .{ if (decl.is_pub) "pub " else "", keyword, decl.name, repr });
    } else {
        try out.print(allocator, "```cyna\n{s}{s} {s}\n```\n\n", .{ if (decl.is_pub) "pub " else "", keyword, decl.name });
    }
    if (decl.doc) |span| try appendDoc(out, allocator, source, span);
    const cases = try sortedByNameToken(ast.EnumCase, allocator, decl.cases);
    defer allocator.free(cases);
    for (cases) |case_decl| {
        if (case_decl.value) |value| {
            try out.print(allocator, "- `{s} = {d}`\n", .{ case_decl.name, value });
        } else {
            try out.print(allocator, "- `{s}`\n", .{case_decl.name});
        }
        if (case_decl.doc) |span| {
            const doc = try doc_comments.render(allocator, source, span);
            defer allocator.free(doc);
            if (doc.len != 0) try out.print(allocator, "  {s}\n", .{doc});
        }
    }
    if (decl.cases.len != 0) try out.append(allocator, '\n');
}

fn appendUnion(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    decl: ast.UnionDecl,
) !void {
    try out.print(allocator, "#### `{s}`\n\n", .{decl.name});
    if (decl.kind == .type_union) {
        try out.appendSlice(allocator, "```cyna\n");
        if (decl.is_pub) try out.appendSlice(allocator, "pub ");
        try out.print(allocator, "union {s} = ", .{decl.name});
        for (decl.variants, 0..) |variant, index| {
            if (index != 0) try out.appendSlice(allocator, " | ");
            const ty = try renderTypeName(allocator, variant);
            defer allocator.free(ty);
            try out.appendSlice(allocator, ty);
        }
        try out.appendSlice(allocator, ";\n```\n\n");
    } else {
        try out.print(allocator, "```cyna\n{s}{s}union {s}\n```\n\n", .{
            if (decl.is_pub) "pub " else "",
            if (decl.layout == .c) "c " else "",
            decl.name,
        });
    }
    if (decl.doc) |span| try appendDoc(out, allocator, source, span);
    const fields = try sortedByNameToken(ast.UnionField, allocator, decl.fields);
    defer allocator.free(fields);
    for (fields) |field| {
        if (field.type_name) |ty| {
            const rendered = try renderTypeName(allocator, ty);
            defer allocator.free(rendered);
            try out.print(allocator, "- `{s}: {s}`\n", .{ field.name, rendered });
        } else {
            try out.print(allocator, "- `{s}`\n", .{field.name});
        }
        if (field.doc) |span| {
            const doc = try doc_comments.render(allocator, source, span);
            defer allocator.free(doc);
            if (doc.len != 0) try out.print(allocator, "  {s}\n", .{doc});
        }
    }
    if (decl.fields.len != 0) try out.append(allocator, '\n');
}

fn appendProtocol(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    decl: ast.ProtocolDecl,
) !void {
    try out.print(allocator, "#### `{s}`\n\n", .{decl.name});
    try out.print(allocator, "```cyna\n{s}protocol {s}\n```\n\n", .{ if (decl.is_pub) "pub " else "", decl.name });
    if (decl.doc) |span| try appendDoc(out, allocator, source, span);
    const associated_types = try sortedByNameToken(ast.AssociatedTypeDecl, allocator, decl.associated_types);
    defer allocator.free(associated_types);
    for (associated_types) |associated| {
        try out.print(allocator, "- `type {s};`\n", .{associated.name});
        if (associated.doc) |span| {
            const doc = try doc_comments.render(allocator, source, span);
            defer allocator.free(doc);
            if (doc.len != 0) try out.print(allocator, "  {s}\n", .{doc});
        }
    }
    const methods = try sortedByNameToken(ast.ProtocolMethod, allocator, decl.methods);
    defer allocator.free(methods);
    for (methods) |method| try appendProtocolMethod(out, allocator, source, decl.name, method);
    if (decl.associated_types.len != 0 or decl.methods.len != 0) try out.append(allocator, '\n');
}

fn appendProtocolMethod(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    owner: []const u8,
    decl: ast.ProtocolMethod,
) !void {
    const signature = try formatSignature(allocator, decl.name, "", decl.params, decl.return_type);
    defer allocator.free(signature);
    try out.print(allocator, "##### `{s}.{s}`\n\n```cyna\n{s}\n```\n\n", .{ owner, decl.name, signature });
    if (decl.doc) |span| try appendDoc(out, allocator, source, span);
}

fn appendFunction(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    decl: ast.Function,
    owner: ?[]const u8,
) !void {
    const qualified_name = if (owner) |type_name|
        try std.fmt.allocPrint(allocator, "{s}.{s}", .{ type_name, decl.name })
    else
        try allocator.dupe(u8, decl.name);
    defer allocator.free(qualified_name);

    var generics: std.ArrayListUnmanaged(u8) = .empty;
    defer generics.deinit(allocator);
    try appendGenericParams(&generics, allocator, decl.type_params);
    const signature = try formatSignature(allocator, decl.name, generics.items, decl.params, decl.return_type);
    defer allocator.free(signature);
    try out.print(allocator, "##### `{s}`\n\n```cyna\n{s}\n```\n\n", .{ qualified_name, signature });
    if (decl.doc) |span| try appendDoc(out, allocator, source, span);
}

fn appendGlobal(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    decl: ast.Global,
) !void {
    try out.print(allocator, "#### `{s}`\n\n", .{decl.name});
    const keyword = if (decl.is_mutable) "var" else "const";
    if (decl.type_name) |ty| {
        const rendered = try renderTypeName(allocator, ty);
        defer allocator.free(rendered);
        try out.print(allocator, "```cyna\n{s}{s} {s}: {s}\n```\n\n", .{ if (decl.is_pub) "pub " else "", keyword, decl.name, rendered });
    } else {
        try out.print(allocator, "```cyna\n{s}{s} {s}\n```\n\n", .{ if (decl.is_pub) "pub " else "", keyword, decl.name });
    }
    if (decl.doc) |span| try appendDoc(out, allocator, source, span);
}

fn appendDoc(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    source: []const u8,
    span: doc_comments.Span,
) !void {
    const text = try doc_comments.render(allocator, source, span);
    defer allocator.free(text);
    if (text.len == 0) return;
    try out.appendSlice(allocator, text);
    try out.appendSlice(allocator, "\n\n");
}

fn formatSignature(
    allocator: std.mem.Allocator,
    name: []const u8,
    generics: []const u8,
    params: anytype,
    return_type: ?ast.TypeName,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.print(allocator, "fn {s}{s}(", .{ name, generics });
    for (params, 0..) |param, index| {
        if (index != 0) try out.appendSlice(allocator, ", ");
        const ty = try renderTypeName(allocator, param.type_name);
        defer allocator.free(ty);
        try out.print(allocator, "{s}: {s}", .{ param.name, ty });
    }
    try out.append(allocator, ')');
    if (return_type) |ty| {
        const rendered = try renderTypeName(allocator, ty);
        defer allocator.free(rendered);
        try out.print(allocator, ": {s}", .{rendered});
    }
    return try out.toOwnedSlice(allocator);
}

fn appendGenericParams(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    params: []ast.GenericParam,
) !void {
    if (params.len == 0) return;
    try out.append(allocator, '<');
    for (params, 0..) |param, index| {
        if (index != 0) try out.appendSlice(allocator, ", ");
        if (param.is_const_value) try out.appendSlice(allocator, "const ");
        try out.print(allocator, "{s}", .{param.name});
        if (param.constraint) |constraint| {
            const rendered = try renderTypeName(allocator, constraint);
            defer allocator.free(rendered);
            try out.print(allocator, ": {s}", .{rendered});
        }
        for (param.extra_constraints) |constraint| {
            const rendered = try renderTypeName(allocator, constraint);
            defer allocator.free(rendered);
            try out.print(allocator, " & {s}", .{rendered});
        }
    }
    try out.append(allocator, '>');
}

fn appendTypeName(out: *std.ArrayListUnmanaged(u8), allocator: std.mem.Allocator, ty: ast.TypeName) error{OutOfMemory}!void {
    const slice_item_optional = ty.is_slice and ty.slice_flags.item_is_optional;
    if (ty.is_optional and !slice_item_optional) try out.append(allocator, '?');
    if (ty.is_ref) {
        try out.append(allocator, '&');
        if (ty.ref_is_const) try out.appendSlice(allocator, "const ");
    }
    if (ty.is_owned) try out.append(allocator, '^');
    if (ty.is_raw) {
        try out.append(allocator, '*');
        if (ty.is_volatile_raw) try out.appendSlice(allocator, "volatile ");
        if (ty.raw_is_const) try out.appendSlice(allocator, "const ");
    }
    if (ty.raw_target) |target| {
        try appendTypeName(out, allocator, target.*);
        return;
    }

    if (ty.is_function) {
        if (ty.function_calling_convention == .c) try out.appendSlice(allocator, "c ");
        try out.appendSlice(allocator, "fn(");
        for (ty.function_params, 0..) |param, index| {
            if (index != 0) try out.appendSlice(allocator, ", ");
            try appendTypeName(out, allocator, param);
        }
        try out.append(allocator, ')');
        if (ty.function_return_type) |return_type| {
            try out.appendSlice(allocator, ": ");
            try appendTypeName(out, allocator, return_type.*);
        }
        return;
    }

    if (ty.is_arrow_callable) {
        try out.append(allocator, '(');
        for (ty.function_params, 0..) |param, index| {
            if (index != 0) try out.appendSlice(allocator, ", ");
            try appendTypeName(out, allocator, param);
        }
        try out.appendSlice(allocator, ") => ");
        if (ty.function_return_type) |return_type| try appendTypeName(out, allocator, return_type.*);
        return;
    }

    if (std.mem.eql(u8, ty.name, "result") and ty.args.len == 2) {
        try appendTypeName(out, allocator, ty.args[0]);
        try out.appendSlice(allocator, " ! ");
        try appendTypeName(out, allocator, ty.args[1]);
        return;
    }
    if (std.mem.eql(u8, ty.name, "|")) {
        for (ty.args, 0..) |member, index| {
            if (index != 0) try out.appendSlice(allocator, " | ");
            try appendTypeName(out, allocator, member);
        }
        return;
    }
    if (std.mem.eql(u8, ty.name, "[:]") or std.mem.eql(u8, ty.name, "[;]")) {
        try out.appendSlice(allocator, ty.name);
        if (ty.args.len != 0) try appendTypeName(out, allocator, ty.args[0]);
        return;
    }
    if (ty.is_slice) {
        try out.appendSlice(allocator, "[]");
        if (ty.slice_flags.is_const) try out.appendSlice(allocator, "const ");
        if (ty.slice_flags.item_is_optional) try out.append(allocator, '?');
        try out.appendSlice(allocator, ty.name);
        try appendTypeArgs(out, allocator, ty.args);
        return;
    }
    if (ty.array_len) |len| {
        try out.print(allocator, "[{d}]", .{len});
    } else if (ty.array_len_name) |len_name| {
        try out.print(allocator, "[{s}]", .{len_name});
    }
    try out.appendSlice(allocator, ty.name);
    try appendTypeArgs(out, allocator, ty.args);
}

fn appendTypeArgs(out: *std.ArrayListUnmanaged(u8), allocator: std.mem.Allocator, args: []ast.TypeName) error{OutOfMemory}!void {
    if (args.len == 0) return;
    try out.append(allocator, '<');
    for (args, 0..) |arg, index| {
        if (index != 0) try out.appendSlice(allocator, ", ");
        try appendTypeName(out, allocator, arg);
    }
    try out.append(allocator, '>');
}
