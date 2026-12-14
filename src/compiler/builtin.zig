const std = @import("std");
const identity = @import("sema/identity.zig");

/// Builtin types are closed language types. They have no source module, but
/// their type and method declarations still live in the ordinary declaration
/// registry so method calls have one identity model with source types.
pub const module_name = "cyna.builtin";
pub const source_name = "<builtin>";

pub const Receiver = enum {
    string,
    sequence,
    sparse,
    slice,
    owned,
};

pub const MethodId = enum {
    string_len,
    string_is_empty,
    string_bytes,
    string_starts_with,
    string_ends_with,
    string_contains,
    string_find,
    string_rfind,
    string_slice,
    string_try_slice,
    sequence_len,
    sequence_capacity,
    sequence_clone,
    sequence_clear,
    sequence_push,
    sequence_reserve,
    sequence_pop,
    sparse_len,
    sparse_clear,
    sparse_contains_index,
    sparse_indices,
    sparse_insert,
    sparse_take,
    slice_len,
    owned_ptr,
    owned_leak,
    string_from,
};

pub const TypeDef = struct {
    receiver: Receiver,
    name: []const u8,
    display_name: []const u8,
};

pub const types = [_]TypeDef{
    .{ .receiver = .string, .name = "string", .display_name = "string" },
    .{ .receiver = .sequence, .name = "[:]", .display_name = "dense storage" },
    .{ .receiver = .sparse, .name = "sparse", .display_name = "sparse storage" },
    .{ .receiver = .slice, .name = "slice", .display_name = "slice" },
    .{ .receiver = .owned, .name = "owned", .display_name = "owned value" },
};

const ValueType = enum {
    void,
    bool,
    usize,
    string,
    optional_usize,
    bytes,
    sequence,
    item,
    optional_item,
    raw_item,
    result_string_slice_error,
};

pub const MethodDef = struct {
    id: MethodId,
    receiver: Receiver,
    name: []const u8,
    mutates_receiver: bool = false,
    is_static: bool = false,
    params: []const ValueType = &.{},
    returns: ValueType = .void,

    pub fn ownerName(self: MethodDef) []const u8 {
        return typeName(self.receiver);
    }
};

pub const methods = [_]MethodDef{
    .{ .id = .string_len, .receiver = .string, .name = "len", .returns = .usize },
    .{ .id = .string_is_empty, .receiver = .string, .name = "is_empty", .returns = .bool },
    .{ .id = .string_bytes, .receiver = .string, .name = "bytes", .returns = .bytes },
    .{ .id = .string_starts_with, .receiver = .string, .name = "starts_with", .params = &.{.string}, .returns = .bool },
    .{ .id = .string_ends_with, .receiver = .string, .name = "ends_with", .params = &.{.string}, .returns = .bool },
    .{ .id = .string_contains, .receiver = .string, .name = "contains", .params = &.{.string}, .returns = .bool },
    .{ .id = .string_find, .receiver = .string, .name = "find", .params = &.{.string}, .returns = .optional_usize },
    .{ .id = .string_rfind, .receiver = .string, .name = "rfind", .params = &.{.string}, .returns = .optional_usize },
    .{ .id = .string_slice, .receiver = .string, .name = "slice", .params = &.{ .usize, .usize }, .returns = .string },
    .{ .id = .string_try_slice, .receiver = .string, .name = "try_slice", .params = &.{ .usize, .usize }, .returns = .result_string_slice_error },
    .{ .id = .sequence_len, .receiver = .sequence, .name = "len", .returns = .usize },
    .{ .id = .sequence_capacity, .receiver = .sequence, .name = "capacity", .returns = .usize },
    .{ .id = .sequence_clone, .receiver = .sequence, .name = "clone", .returns = .sequence },
    .{ .id = .sequence_clear, .receiver = .sequence, .name = "clear", .mutates_receiver = true },
    .{ .id = .sequence_push, .receiver = .sequence, .name = "push", .mutates_receiver = true, .params = &.{.item} },
    .{ .id = .sequence_reserve, .receiver = .sequence, .name = "reserve", .mutates_receiver = true, .params = &.{.usize} },
    .{ .id = .sequence_pop, .receiver = .sequence, .name = "pop", .mutates_receiver = true, .returns = .optional_item },
    .{ .id = .sparse_len, .receiver = .sparse, .name = "len", .returns = .usize },
    .{ .id = .sparse_clear, .receiver = .sparse, .name = "clear", .mutates_receiver = true },
    .{ .id = .sparse_contains_index, .receiver = .sparse, .name = "contains_index", .params = &.{.usize}, .returns = .bool },
    .{ .id = .sparse_indices, .receiver = .sparse, .name = "indices", .returns = .sequence },
    .{ .id = .sparse_insert, .receiver = .sparse, .name = "insert", .mutates_receiver = true, .params = &.{ .usize, .item } },
    .{ .id = .sparse_take, .receiver = .sparse, .name = "take", .mutates_receiver = true, .params = &.{.usize}, .returns = .optional_item },
    .{ .id = .slice_len, .receiver = .slice, .name = "len", .returns = .usize },
    .{ .id = .owned_ptr, .receiver = .owned, .name = "ptr", .returns = .raw_item },
    .{ .id = .owned_leak, .receiver = .owned, .name = "leak", .mutates_receiver = true, .returns = .raw_item },
    .{ .id = .string_from, .receiver = .string, .name = "from", .is_static = true, .params = &.{.bytes}, .returns = .string },
};

pub fn typeName(receiver: Receiver) []const u8 {
    return switch (receiver) {
        .string => "string",
        .sequence => "[:]",
        .sparse => "sparse",
        .slice => "slice",
        .owned => "owned",
    };
}

pub fn resolveMethod(receiver: Receiver, name: []const u8) ?*const MethodDef {
    for (&methods) |*method| {
        if (method.receiver != receiver) continue;
        if (method.is_static) continue;
        if (std.mem.eql(u8, method.name, name)) return method;
    }
    return null;
}

pub fn receiverForOwner(owner: []const u8) ?Receiver {
    for (types) |type_def| {
        if (std.mem.eql(u8, type_def.name, owner)) return type_def.receiver;
    }
    return null;
}

pub fn resolveStaticMethod(owner: []const u8, name: []const u8) ?*const MethodDef {
    const receiver = receiverForOwner(owner) orelse return null;
    for (&methods) |*method| {
        if (method.receiver != receiver or !method.is_static) continue;
        if (std.mem.eql(u8, method.name, name)) return method;
    }
    return null;
}

pub fn definition(id: MethodId) *const MethodDef {
    for (&methods) |*method| {
        if (method.id == id) return method;
    }
    unreachable;
}

pub fn typeDef(receiver: Receiver) *const TypeDef {
    for (&types) |*def| {
        if (def.receiver == receiver) return def;
    }
    unreachable;
}

/// Register the closed builtin type and method catalog into the compilation's
/// declaration registry.
pub fn registerDecls(registry: *identity.Registry) identity.RegisterError!void {
    const source_id = registry.findSource(source_name) orelse try registry.registerSource(source_name);
    const module_id = registry.findModule(module_name) orelse try registry.registerModule(source_id, module_name);
    for (types) |type_def| {
        _ = try registry.registerDecl(module_id, null, type_def.name, .type_alias);
    }
    for (methods) |method| {
        _ = try registry.registerDeclWithMetadata(
            module_id,
            method.ownerName(),
            method.name,
            .function,
            .{ .builtin_method = @backingInt(method.id) },
            null,
        );
    }
}

pub fn typeDeclId(registry: *identity.Registry, receiver: Receiver) ?identity.DeclId {
    const module_id = registry.findModule(module_name) orelse return null;
    return registry.findDecl(module_id, null, typeName(receiver), .type_alias) catch null;
}

pub fn methodDeclId(registry: *identity.Registry, receiver: Receiver, name: []const u8) ?identity.DeclId {
    const module_id = registry.findModule(module_name) orelse return null;
    return registry.findDecl(module_id, typeName(receiver), name, .function) catch null;
}

pub fn methodDeclIdForId(registry: *identity.Registry, id: MethodId) ?identity.DeclId {
    const method = definition(id);
    return methodDeclId(registry, method.receiver, method.name);
}

comptime {
    if (methods.len != @typeInfo(MethodId).@"enum".field_names.len) {
        @compileError("builtin method catalog must define every method id exactly once");
    }
    for (methods, 0..) |method, i| {
        if (@backingInt(method.id) != i) {
            @compileError("builtin method catalog must follow MethodId order");
        }
        for (methods[i + 1 ..]) |other| {
            if (method.receiver == other.receiver and std.mem.eql(u8, method.name, other.name)) {
                @compileError("builtin method catalog contains a duplicate method");
            }
        }
    }
}

test "builtin catalog registers one declaration per type and method" {
    var registry = identity.Registry.init(std.testing.allocator);
    defer registry.deinit();
    try registerDecls(&registry);
    for (types) |type_def| {
        try std.testing.expect(typeDeclId(&registry, type_def.receiver) != null);
    }
    for (methods) |method| {
        try std.testing.expect(methodDeclId(&registry, method.receiver, method.name) != null);
        try std.testing.expectEqual(method.id, definition(method.id).id);
    }
}

test "builtin method lookup is receiver-typed" {
    try std.testing.expectEqual(MethodId.string_len, resolveMethod(.string, "len").?.id);
    try std.testing.expect(resolveMethod(.string, "clone") == null);
    try std.testing.expectEqual(MethodId.sequence_clone, resolveMethod(.sequence, "clone").?.id);
    try std.testing.expect(resolveMethod(.slice, "clone") == null);
    try std.testing.expectEqual(MethodId.owned_leak, resolveMethod(.owned, "leak").?.id);
    try std.testing.expect(resolveMethod(.string, "from") == null);
    try std.testing.expectEqual(MethodId.string_from, resolveStaticMethod("string", "from").?.id);
    try std.testing.expect(resolveStaticMethod("std.thread", "from") == null);
}
