const std = @import("std");
const ast = @import("parser/ast.zig");
const language_contracts = @import("language_contracts.zig");

pub const Primitive = enum {
    void,
    c_void,
    bool,
    rune,
    string,
    c_str,
};

pub const FloatDomain = enum {
    fixed,
    c_float,
    c_double,
};

pub const CallableKind = enum {
    function,
    arrow,
};

pub const CallingConvention = enum {
    cyna,
    c,
};

pub const Dialect = enum {
    display,
    diagnostic,
    key,
    debug,
    syntax,
};

pub const Named = struct {
    name: []const u8,
    module_name: ?[]const u8 = null,
};

pub const ArrayLen = union(enum) {
    value: usize,
    name: []const u8,
};

pub fn Argument(comptime Id: type) type {
    return union(enum) {
        type: Id,
        const_usize: usize,
    };
}

pub fn VectorElement(comptime Id: type) type {
    return union(enum) {
        item: Id,
        scalar: struct {
            bits: u16,
            signed: ?bool = null,
        },
    };
}

pub const ShowGenericArgs = enum {
    never,
    always,
    key_only,
};

pub fn Node(comptime Id: type) type {
    return union(enum) {
        primitive: Primitive,
        inferred_integer,
        inferred_float,
        integer: struct {
            bits: u16,
            signed: bool,
            name: ?[]const u8 = null,
        },
        float: struct {
            format: @import("float_format.zig").Format,
            bits: u16,
            domain: FloatDomain,
        },
        vector: struct {
            lanes: usize,
            element: VectorElement(Id),
        },
        mask: usize,
        generic_parameter: struct {
            name: []const u8,
            scope: u64,
        },
        nominal: Named,
        generic_instance: struct {
            name: Named,
            args: []const Argument(Id),
            show_args: ShowGenericArgs,
        },
        optional: Id,
        array: struct {
            len: ArrayLen,
            item: Id,
        },
        tuple: []const Id,
        dense_array: Id,
        sparse_array: Id,
        slice: struct {
            item: Id,
            is_const: bool,
        },
        result: struct {
            ok: Id,
            err: Id,
        },
        error_union: []const Id,
        ref_: struct {
            target: Id,
            is_const: bool,
        },
        owned: Id,
        raw: struct {
            target: Id,
            is_const: bool,
            is_volatile: bool,
        },
        callable: struct {
            kind: CallableKind,
            calling_convention: CallingConvention,
            params: []const Id,
            return_type: Id,
        },
    };
}

pub fn Formatter(comptime Adapter: type) type {
    const Id = Adapter.Id;
    const Error = Adapter.Error;
    const SpellingNode = Node(Id);

    return struct {
        pub fn format(
            allocator: std.mem.Allocator,
            context: Adapter.Context,
            id: Id,
            dialect: Dialect,
        ) Error![]u8 {
            var buf: std.ArrayListUnmanaged(u8) = .empty;
            errdefer buf.deinit(allocator);
            try append(allocator, &buf, context, id, dialect);
            return try buf.toOwnedSlice(allocator);
        }

        pub fn append(
            allocator: std.mem.Allocator,
            buf: *std.ArrayListUnmanaged(u8),
            context: Adapter.Context,
            id: Id,
            dialect: Dialect,
        ) Error!void {
            var scratch = std.heap.ArenaAllocator.init(allocator);
            defer scratch.deinit();
            try appendId(allocator, scratch.allocator(), buf, context, id, dialect);
        }

        fn appendId(
            allocator: std.mem.Allocator,
            scratch: std.mem.Allocator,
            buf: *std.ArrayListUnmanaged(u8),
            context: Adapter.Context,
            id: Id,
            dialect: Dialect,
        ) Error!void {
            const value = try Adapter.view(context, scratch, id);
            try appendNode(allocator, scratch, buf, context, value, dialect);
        }

        fn appendNode(
            allocator: std.mem.Allocator,
            scratch: std.mem.Allocator,
            buf: *std.ArrayListUnmanaged(u8),
            context: Adapter.Context,
            value: SpellingNode,
            dialect: Dialect,
        ) Error!void {
            switch (value) {
                .primitive => |primitive| try buf.appendSlice(allocator, switch (primitive) {
                    .void => "void",
                    .c_void => "c_void",
                    .bool => "bool",
                    .rune => "char",
                    .string => "string",
                    .c_str => "c_str",
                }),
                .inferred_integer => try buf.appendSlice(allocator, "int"),
                .inferred_float => try buf.appendSlice(allocator, "float"),
                .integer => |integer| {
                    if (integer.name) |name| {
                        try buf.appendSlice(allocator, name);
                    } else {
                        try buf.print(allocator, "{c}{d}", .{
                            if (integer.signed) @as(u8, 'i') else @as(u8, 'u'),
                            integer.bits,
                        });
                    }
                },
                .float => |value_float| try buf.appendSlice(allocator, switch (value_float.domain) {
                    .fixed => if (value_float.format == .bfloat) "bf16" else if (value_float.bits == 16) "f16" else if (value_float.bits == 32) "f32" else "f64",
                    .c_float => "c_float",
                    .c_double => "c_double",
                }),
                .vector => |vector| switch (vector.element) {
                    .item => |item| {
                        try buf.appendSlice(allocator, "vector<");
                        try appendId(allocator, scratch, buf, context, item, dialect);
                        try buf.print(allocator, ", {}>", .{vector.lanes});
                    },
                    .scalar => |scalar| if (scalar.signed) |signed|
                        try buf.print(allocator, "<{} x {c}{}>", .{
                            vector.lanes,
                            @as(u8, if (signed) 'i' else 'u'),
                            scalar.bits,
                        })
                    else
                        try buf.print(allocator, "<{} x {s}>", .{
                            vector.lanes,
                            if (scalar.bits == 32) "float" else "double",
                        }),
                },
                .mask => |lanes| {
                    if (dialect == .debug) {
                        try buf.print(allocator, "<{} x i1>", .{lanes});
                    } else {
                        try buf.print(allocator, "mask<{}>", .{lanes});
                    }
                },
                .generic_parameter => |parameter| {
                    if (dialect == .key) {
                        try buf.print(allocator, "{s}@{d}", .{ parameter.name, parameter.scope });
                    } else {
                        try buf.appendSlice(allocator, parameter.name);
                    }
                },
                .nominal => |nominal| try appendNominal(allocator, buf, nominal, dialect),
                .generic_instance => |instance| {
                    try appendNominal(allocator, buf, instance.name, dialect);
                    const show_args = switch (instance.show_args) {
                        .never => false,
                        .always => true,
                        .key_only => dialect == .key,
                    };
                    if (show_args and instance.args.len != 0) {
                        try buf.append(allocator, '<');
                        for (instance.args, 0..) |arg, index| {
                            if (index != 0) try buf.appendSlice(allocator, ", ");
                            switch (arg) {
                                .type => |arg_type| try appendId(allocator, scratch, buf, context, arg_type, dialect),
                                .const_usize => |number| try buf.print(allocator, "{d}", .{number}),
                            }
                        }
                        try buf.append(allocator, '>');
                    }
                },
                .optional => |payload| {
                    try buf.append(allocator, '?');
                    try appendId(allocator, scratch, buf, context, payload, dialect);
                },
                .array => |array_value| {
                    try buf.append(allocator, '[');
                    switch (array_value.len) {
                        .value => |number| try buf.print(allocator, "{d}", .{number}),
                        .name => |name| try buf.appendSlice(allocator, name),
                    }
                    try buf.append(allocator, ']');
                    try appendId(allocator, scratch, buf, context, array_value.item, dialect);
                },
                .tuple => |members| {
                    try buf.append(allocator, '(');
                    for (members, 0..) |member, index| {
                        if (index != 0) try buf.appendSlice(allocator, ", ");
                        try appendId(allocator, scratch, buf, context, member, dialect);
                    }
                    if (members.len == 1) try buf.append(allocator, ',');
                    try buf.append(allocator, ')');
                },
                .dense_array => |item| {
                    try buf.appendSlice(allocator, "[:]");
                    try appendId(allocator, scratch, buf, context, item, dialect);
                },
                .sparse_array => |item| {
                    try buf.appendSlice(allocator, "[;]");
                    try appendId(allocator, scratch, buf, context, item, dialect);
                },
                .slice => |slice| {
                    if (dialect == .debug) {
                        try buf.appendSlice(allocator, "[]");
                    } else {
                        try buf.appendSlice(allocator, if (slice.is_const) "[]const " else "[]");
                    }
                    try appendId(allocator, scratch, buf, context, slice.item, dialect);
                },
                .result => |result| {
                    try appendId(allocator, scratch, buf, context, result.ok, dialect);
                    try buf.append(allocator, '!');
                    try appendId(allocator, scratch, buf, context, result.err, dialect);
                },
                .error_union => |members| {
                    for (members, 0..) |member, index| {
                        if (index != 0) try buf.appendSlice(allocator, " | ");
                        try appendId(allocator, scratch, buf, context, member, dialect);
                    }
                },
                .ref_ => |ref| {
                    try buf.appendSlice(allocator, if (ref.is_const) "&const " else "&");
                    try appendId(allocator, scratch, buf, context, ref.target, dialect);
                },
                .owned => |target| {
                    try buf.append(allocator, '^');
                    try appendId(allocator, scratch, buf, context, target, dialect);
                },
                .raw => |raw| {
                    try buf.append(allocator, '*');
                    if (raw.is_const) try buf.appendSlice(allocator, "const ");
                    if (dialect != .key and raw.is_volatile) try buf.appendSlice(allocator, "volatile ");
                    try appendId(allocator, scratch, buf, context, raw.target, dialect);
                },
                .callable => |callable| {
                    if (callable.kind == .function) {
                        if (callable.calling_convention == .c) try buf.appendSlice(allocator, "c ");
                        try buf.appendSlice(allocator, "fn(");
                    } else {
                        try buf.append(allocator, '(');
                    }
                    for (callable.params, 0..) |param, index| {
                        if (index != 0) try buf.appendSlice(allocator, ", ");
                        try appendId(allocator, scratch, buf, context, param, dialect);
                    }
                    if (dialect == .syntax and callable.kind == .function) {
                        try buf.appendSlice(allocator, "): ");
                    } else {
                        try buf.appendSlice(allocator, ") => ");
                    }
                    try appendId(allocator, scratch, buf, context, callable.return_type, dialect);
                },
            }
        }

        fn appendNominal(
            allocator: std.mem.Allocator,
            buf: *std.ArrayListUnmanaged(u8),
            nominal: Named,
            dialect: Dialect,
        ) Error!void {
            if ((dialect == .diagnostic or dialect == .key)) {
                if (nominal.module_name) |module_name| {
                    if (module_name.len != 0) {
                        try buf.appendSlice(allocator, module_name);
                        try buf.append(allocator, '.');
                    }
                }
            }
            try buf.appendSlice(allocator, nominal.name);
        }
    };
}

const AstNode = Node(u32);

const AstAdapter = struct {
    pub const Id = u32;
    pub const Context = struct {
        nodes: []const AstNode,
    };
    pub const Error = error{OutOfMemory};

    pub fn view(context: Context, scratch: std.mem.Allocator, id: Id) Error!AstNode {
        _ = scratch;
        return context.nodes[id];
    }
};

pub fn formatAst(allocator: std.mem.Allocator, ty: ast.TypeName) ![]u8 {
    var scratch = std.heap.ArenaAllocator.init(allocator);
    defer scratch.deinit();
    var builder = AstBuilder{};
    const root = try builder.build(scratch.allocator(), ty);
    const nodes = try builder.nodes.toOwnedSlice(scratch.allocator());
    return Formatter(AstAdapter).format(allocator, .{ .nodes = nodes }, root, .syntax);
}

const AstBuilder = struct {
    nodes: std.ArrayListUnmanaged(AstNode) = .empty,

    fn build(self: *AstBuilder, allocator: std.mem.Allocator, ty: ast.TypeName) !u32 {
        if (ty.is_inline_error_union) {
            const members = try allocator.alloc(u32, ty.args.len);
            for (ty.args, members) |member, *out| out.* = try self.build(allocator, member);
            return try self.add(allocator, .{ .error_union = members });
        }

        if (ty.is_optional and (ty.is_owned or ty.is_raw)) {
            var payload = ty;
            payload.is_optional = false;
            const child = try self.build(allocator, payload);
            return try self.add(allocator, .{ .optional = child });
        }

        if (ty.is_ref) {
            var target = ty;
            target.is_ref = false;
            target.ref_is_const = false;
            const child = try self.build(allocator, target);
            return try self.add(allocator, .{ .ref_ = .{ .target = child, .is_const = ty.ref_is_const } });
        }

        if (ty.is_owned) {
            var target = ty;
            target.is_owned = false;
            const child = try self.build(allocator, target);
            return try self.add(allocator, .{ .owned = child });
        }

        if (ty.is_raw) {
            const target_ty = if (ty.raw_target) |target| target.* else blk: {
                var target = ty;
                target.is_raw = false;
                target.raw_is_const = false;
                target.is_volatile_raw = false;
                target.raw_target = null;
                target.is_optional = false;
                break :blk target;
            };
            const child = try self.build(allocator, target_ty);
            return try self.add(allocator, .{ .raw = .{
                .target = child,
                .is_const = ty.raw_is_const,
                .is_volatile = ty.is_volatile_raw,
            } });
        }

        if (ty.is_slice) {
            var item = ty;
            item.is_slice = false;
            item.is_optional = ty.slice_flags.item_is_optional;
            item.slice_flags = .{};
            const child = try self.build(allocator, item);
            const slice = try self.add(allocator, .{ .slice = .{
                .item = child,
                .is_const = ty.slice_flags.is_const,
            } });
            if (ty.is_optional and !ty.slice_flags.item_is_optional) {
                return try self.add(allocator, .{ .optional = slice });
            }
            return slice;
        }

        if (ty.is_function or ty.is_arrow_callable) {
            const params = try allocator.alloc(u32, ty.function_params.len);
            for (ty.function_params, params) |param, *out| out.* = try self.build(allocator, param);
            const return_type = if (ty.function_return_type) |return_ty|
                try self.build(allocator, return_ty.*)
            else
                try self.add(allocator, .{ .primitive = .void });
            const callable = try self.add(allocator, .{ .callable = .{
                .kind = if (ty.is_function) .function else .arrow,
                .calling_convention = switch (ty.function_calling_convention) {
                    .c => .c,
                    .cyna => .cyna,
                },
                .params = params,
                .return_type = return_type,
            } });
            if (ty.is_optional) return try self.add(allocator, .{ .optional = callable });
            return callable;
        }

        if (std.mem.eql(u8, ty.name, "()")) {
            const members = try allocator.alloc(u32, ty.args.len);
            for (ty.args, members) |member, *out| out.* = try self.build(allocator, member);
            return try self.add(allocator, .{ .tuple = members });
        }

        if (std.mem.eql(u8, ty.name, "[:]") and ty.args.len == 1) {
            return try self.add(allocator, .{ .dense_array = try self.build(allocator, ty.args[0]) });
        }

        if (std.mem.eql(u8, ty.name, "[;]") and ty.args.len == 1) {
            return try self.add(allocator, .{ .sparse_array = try self.build(allocator, ty.args[0]) });
        }

        if (std.mem.eql(u8, ty.name, language_contracts.result_type_name) and ty.args.len == 2) {
            const ok = try self.build(allocator, ty.args[0]);
            const err = try self.build(allocator, ty.args[1]);
            const result = try self.add(allocator, .{ .result = .{ .ok = ok, .err = err } });
            if (ty.is_optional) return try self.add(allocator, .{ .optional = result });
            return result;
        }

        const args = try allocator.alloc(Argument(u32), ty.args.len);
        for (ty.args, args) |arg, *out| {
            out.* = if (arg.is_const_value_arg)
                .{ .const_usize = arg.const_value orelse 0 }
            else
                .{ .type = try self.build(allocator, arg) };
        }
        var core = try self.add(allocator, .{ .generic_instance = .{
            .name = .{ .name = ty.name },
            .args = args,
            .show_args = if (args.len == 0) .never else .always,
        } });

        if (ty.array_len) |len| {
            core = try self.add(allocator, .{ .array = .{ .len = .{ .value = len }, .item = core } });
        } else if (ty.array_len_name) |name| {
            core = try self.add(allocator, .{ .array = .{ .len = .{ .name = name }, .item = core } });
        }

        if (ty.is_optional) {
            core = try self.add(allocator, .{ .optional = core });
        }
        return core;
    }

    fn add(self: *AstBuilder, allocator: std.mem.Allocator, node: AstNode) !u32 {
        const index: u32 = @intCast(self.nodes.items.len);
        try self.nodes.append(allocator, node);
        return index;
    }
};
