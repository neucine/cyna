const std = @import("std");
const ast = @import("parser/ast.zig");
const identity = @import("sema/identity.zig");

/// Stable compiler identity for language surfaces and compiler-known package
/// contracts. Source spellings are resolved here once; downstream phases
/// should carry `Id` rather than repeat textual comparisons.
pub const Id = enum {
    builtin_print,
    builtin_println,
    builtin_eprint,
    builtin_eprintln,
    builtin_assert,
    /// Compare the values behind two immutable borrows. Declared explicitly
    /// by compiler-owned core source as `@intrinsic("value.eq")`.
    value_eq,
    sync_share,
    arc_new,
    slice_swap,
    simd_splat,
    simd_load,
    simd_tail_mask,
    simd_masked_load,
    simd_masked_store,
    simd_store,
    simd_select,
    simd_abs,
    simd_min,
    simd_max,
    simd_sqrt,
    simd_mul_add,
    simd_permute,
    simd_shuffle,
    simd_any,
    simd_all,
    simd_reduce_add,
    simd_reduce_add_wrapping,
    simd_reduce_and,
    simd_reduce_or,
    simd_reduce_xor,
    simd_reduce_min,
    simd_reduce_max,
    spawn,
    embedded_task_spawn,
    task_group_spawn,
    task_group_spawn_context,
    task_context_spawn,
    task_result_take,
    owned_from_raw,
    syntax_index,
    syntax_index_set,
    syntax_iter,
    syntax_iter_has_next,
    syntax_iter_next,
    syntax_iter_item,
    interpolate,
    interpolate_into,
};

pub const Category = enum {
    language_builtin,
    compiler_primitive,
    standard_library,
    embedded_contract,
    hosted_primitive,
    language_syntax,
};

pub const Definition = struct {
    id: Id,
    category: Category,
    module_name: ?[]const u8 = null,
    owner: ?[]const u8 = null,
    name: []const u8,
    intrinsic_name: ?[]const u8 = null,
    signature: []const u8 = "",
    mutates_receiver: bool = false,
};

pub const definitions = [_]Definition{
    .{ .id = .builtin_print, .category = .language_builtin, .module_name = "std.prelude", .name = "print", .intrinsic_name = "print", .signature = "fn print<T>(value: T): void" },
    .{ .id = .builtin_println, .category = .language_builtin, .module_name = "std.prelude", .name = "println", .intrinsic_name = "println", .signature = "fn println<T>(value: T): void" },
    .{ .id = .builtin_eprint, .category = .language_builtin, .module_name = "std.prelude", .name = "eprint", .intrinsic_name = "eprint", .signature = "fn eprint<T>(value: T): void" },
    .{ .id = .builtin_eprintln, .category = .language_builtin, .module_name = "std.prelude", .name = "eprintln", .intrinsic_name = "eprintln", .signature = "fn eprintln<T>(value: T): void" },
    .{ .id = .builtin_assert, .category = .language_builtin, .module_name = "std.prelude", .name = "assert", .intrinsic_name = "assert", .signature = "fn assert(condition: bool): void" },
    .{ .id = .value_eq, .category = .compiler_primitive, .module_name = "std.prelude", .name = "value_eq", .intrinsic_name = "value.eq", .signature = "fn value_eq<T>(left: &const T, right: &const T): bool" },
    .{ .id = .sync_share, .category = .standard_library, .module_name = "std.sync", .name = "sync_share", .intrinsic_name = "sync_share", .signature = "fn sync_share<T>(value: T): Shared<T>" },
    .{ .id = .arc_new, .category = .standard_library, .module_name = "std.own", .name = "arc_new", .intrinsic_name = "arc_new", .signature = "fn arc_new<T>(value: T): Arc<T>" },
    .{ .id = .slice_swap, .category = .standard_library, .module_name = "std.slice", .name = "swap", .intrinsic_name = "slice_swap", .signature = "fn swap<T>(items: []T, left: usize, right: usize): void" },
    .{ .id = .simd_splat, .category = .standard_library, .module_name = "std.simd", .name = "splat", .intrinsic_name = "simd_splat", .signature = "fn splat<T, const N: usize>(value: T): vector<T, N>" },
    .{ .id = .simd_load, .category = .standard_library, .module_name = "std.simd", .name = "load", .intrinsic_name = "simd_load", .signature = "fn load<T, const N: usize>(items: []const T, index: usize): vector<T, N>" },
    .{ .id = .simd_tail_mask, .category = .standard_library, .module_name = "std.simd", .name = "tail_mask", .intrinsic_name = "simd_tail_mask", .signature = "fn tail_mask<const N: usize>(remaining: usize): mask<N>" },
    .{ .id = .simd_masked_load, .category = .standard_library, .module_name = "std.simd", .name = "masked_load", .intrinsic_name = "simd_masked_load", .signature = "fn masked_load<T, const N: usize>(items: []const T, index: usize, mask: mask<N>, fallback: vector<T, N>): vector<T, N>" },
    .{ .id = .simd_masked_store, .category = .standard_library, .module_name = "std.simd", .name = "masked_store", .intrinsic_name = "simd_masked_store", .signature = "fn masked_store<T, const N: usize>(items: []T, index: usize, mask: mask<N>, value: vector<T, N>): void" },
    .{ .id = .simd_store, .category = .standard_library, .module_name = "std.simd", .name = "store", .intrinsic_name = "simd_store", .signature = "fn store<T, const N: usize>(items: []T, index: usize, value: vector<T, N>): void" },
    .{ .id = .simd_select, .category = .standard_library, .module_name = "std.simd", .name = "select", .intrinsic_name = "simd_select", .signature = "fn select<T, const N: usize>(condition: mask<N>, yes: vector<T, N>, no: vector<T, N>): vector<T, N>" },
    .{ .id = .simd_abs, .category = .standard_library, .module_name = "std.simd", .name = "abs", .intrinsic_name = "simd_abs", .signature = "fn abs<T, const N: usize>(value: vector<T, N>): vector<T, N>" },
    .{ .id = .simd_min, .category = .standard_library, .module_name = "std.simd", .name = "min", .intrinsic_name = "simd_min", .signature = "fn min<T, const N: usize>(left: vector<T, N>, right: vector<T, N>): vector<T, N>" },
    .{ .id = .simd_max, .category = .standard_library, .module_name = "std.simd", .name = "max", .intrinsic_name = "simd_max", .signature = "fn max<T, const N: usize>(left: vector<T, N>, right: vector<T, N>): vector<T, N>" },
    .{ .id = .simd_sqrt, .category = .standard_library, .module_name = "std.simd", .name = "sqrt", .intrinsic_name = "simd_sqrt", .signature = "fn sqrt<T, const N: usize>(value: vector<T, N>): vector<T, N>" },
    .{ .id = .simd_mul_add, .category = .standard_library, .module_name = "std.simd", .name = "mul_add", .intrinsic_name = "simd_mul_add", .signature = "fn mul_add<T, const N: usize>(a: vector<T, N>, b: vector<T, N>, c: vector<T, N>): vector<T, N>" },
    .{ .id = .simd_permute, .category = .standard_library, .module_name = "std.simd", .name = "permute", .intrinsic_name = "simd_permute", .signature = "fn permute<T, const N: usize>(value: vector<T, N>, indices: [N]usize): vector<T, N>" },
    .{ .id = .simd_shuffle, .category = .standard_library, .module_name = "std.simd", .name = "shuffle", .intrinsic_name = "simd_shuffle", .signature = "fn shuffle<T, const N: usize>(left: vector<T, N>, right: vector<T, N>, indices: [N]usize): vector<T, N>" },
    .{ .id = .simd_any, .category = .standard_library, .module_name = "std.simd", .name = "any", .intrinsic_name = "simd_any", .signature = "fn any<const N: usize>(value: mask<N>): bool" },
    .{ .id = .simd_all, .category = .standard_library, .module_name = "std.simd", .name = "all", .intrinsic_name = "simd_all", .signature = "fn all<const N: usize>(value: mask<N>): bool" },
    .{ .id = .simd_reduce_add, .category = .standard_library, .module_name = "std.simd", .name = "reduce_add", .intrinsic_name = "simd_reduce_add", .signature = "fn reduce_add<T, const N: usize>(value: vector<T, N>): T" },
    .{ .id = .simd_reduce_add_wrapping, .category = .standard_library, .module_name = "std.simd", .name = "reduce_add_wrapping", .intrinsic_name = "simd_reduce_add_wrapping", .signature = "fn reduce_add_wrapping<T, const N: usize>(value: vector<T, N>): T" },
    .{ .id = .simd_reduce_and, .category = .standard_library, .module_name = "std.simd", .name = "reduce_and", .intrinsic_name = "simd_reduce_and", .signature = "fn reduce_and<T, const N: usize>(value: vector<T, N>): T" },
    .{ .id = .simd_reduce_or, .category = .standard_library, .module_name = "std.simd", .name = "reduce_or", .intrinsic_name = "simd_reduce_or", .signature = "fn reduce_or<T, const N: usize>(value: vector<T, N>): T" },
    .{ .id = .simd_reduce_xor, .category = .standard_library, .module_name = "std.simd", .name = "reduce_xor", .intrinsic_name = "simd_reduce_xor", .signature = "fn reduce_xor<T, const N: usize>(value: vector<T, N>): T" },
    .{ .id = .simd_reduce_min, .category = .standard_library, .module_name = "std.simd", .name = "reduce_min", .intrinsic_name = "simd_reduce_min", .signature = "fn reduce_min<T, const N: usize>(value: vector<T, N>): T" },
    .{ .id = .simd_reduce_max, .category = .standard_library, .module_name = "std.simd", .name = "reduce_max", .intrinsic_name = "simd_reduce_max", .signature = "fn reduce_max<T, const N: usize>(value: vector<T, N>): T" },
    .{ .id = .spawn, .category = .standard_library, .module_name = "std.thread", .name = "spawn", .intrinsic_name = "spawn", .signature = "fn spawn<T>(entry: fn (T): void, value: T): Thread ! ThreadError" },
    .{ .id = .embedded_task_spawn, .category = .embedded_contract, .module_name = "embedded.task", .name = "spawn" },
    .{ .id = .task_group_spawn, .category = .hosted_primitive, .module_name = "std.thread", .name = "group_spawn_impl", .intrinsic_name = "task_group_spawn", .signature = "fn group_spawn_impl<T, R>(group_raw: c_ulong, entry: fn (T): R, input: T): TaskSpawnRaw" },
    .{ .id = .task_group_spawn_context, .category = .hosted_primitive, .module_name = "std.thread", .name = "group_spawn_context_impl", .intrinsic_name = "task_group_spawn_context", .signature = "fn group_spawn_context_impl<T, R>(group_raw: c_ulong, entry: fn (&TaskContext, T): R, input: T): TaskSpawnRaw" },
    .{ .id = .task_context_spawn, .category = .hosted_primitive, .module_name = "std.thread", .name = "task_context_spawn_impl", .intrinsic_name = "task_context_spawn", .signature = "fn task_context_spawn_impl<T, R>(context_raw: *c_void, entry: fn (&TaskContext, T): R, input: T): TaskSpawnRaw" },
    .{ .id = .task_result_take, .category = .hosted_primitive, .module_name = "std.thread", .name = "task_result_take_impl", .intrinsic_name = "task_result_take", .signature = "fn task_result_take_impl<R>(task: Task<R>, result: *c_void): R ! TaskStatus" },
    .{ .id = .owned_from_raw, .category = .compiler_primitive, .module_name = "std.prelude", .name = "owned_from_raw", .intrinsic_name = "owned_from_raw", .signature = "fn owned_from_raw<T>(raw: *T): T" },
    .{ .id = .syntax_index, .category = .language_syntax, .name = "index" },
    .{ .id = .syntax_index_set, .category = .language_syntax, .name = "index_set", .mutates_receiver = true },
    .{ .id = .syntax_iter, .category = .language_syntax, .name = "iter" },
    .{ .id = .syntax_iter_has_next, .category = .language_syntax, .name = "iter_has_next" },
    .{ .id = .syntax_iter_next, .category = .language_syntax, .name = "iter_next", .mutates_receiver = true },
    .{ .id = .syntax_iter_item, .category = .language_syntax, .name = "iter_item" },
    .{ .id = .interpolate, .category = .compiler_primitive, .module_name = "std.prelude", .name = "interpolate", .intrinsic_name = "interpolate", .signature = "fn interpolate(text: string): string" },
    .{ .id = .interpolate_into, .category = .compiler_primitive, .module_name = "std.fmt", .name = "interpolate_into", .intrinsic_name = "interpolate_into", .signature = "fn interpolate_into(dest: []u8, text: string): usize ! FormatError" },
};

comptime {
    @setEvalBranchQuota(10_000);
    if (definitions.len != @typeInfo(Id).@"enum".field_names.len) {
        @compileError("intrinsic registry must define every Id exactly once");
    }
    for (definitions, 0..) |candidate, i| {
        if (@backingInt(candidate.id) != i) {
            @compileError("intrinsic registry definitions must follow Id order");
        }
        for (definitions[i + 1 ..]) |other| {
            if (candidate.module_name != null and
                other.module_name != null and
                optionalEql(candidate.module_name, other.module_name) and
                optionalEql(candidate.owner, other.owner) and
                std.mem.eql(u8, candidate.name, other.name))
            {
                @compileError("intrinsic registry contains a duplicate declaration key");
            }
            if (candidate.category != .language_syntax and
                other.category != .language_syntax and
                candidate.category != .hosted_primitive and
                other.category != .hosted_primitive and
                optionalEql(callOwner(candidate), callOwner(other)) and
                std.mem.eql(u8, candidate.name, other.name))
            {
                @compileError("intrinsic registry contains an ambiguous call surface");
            }
        }
    }
}

pub fn definition(id: Id) Definition {
    return definitions[@backingInt(id)];
}

pub fn fromDecl(decl: identity.Decl) ?Id {
    const code = (decl.callable orelse return null).intrinsicCode() orelse return null;
    return @fromBackingInt(@intCast(code));
}

pub fn forDeclId(registry: *const identity.Registry, decl_id: identity.DeclId) ?Id {
    const decl = registry.decl(decl_id) orelse return null;
    return fromDecl(decl.*);
}

pub fn resolveSyntaxRole(role: ?ast.SyntaxRole) ?Id {
    return switch (role orelse return null) {
        .index => .syntax_index,
        .index_set => .syntax_index_set,
        .iter => .syntax_iter,
        .iter_has_next => .syntax_iter_has_next,
        .iter_next => .syntax_iter_next,
        .iter_item => .syntax_iter_item,
    };
}

/// Resolve the stable identifier written in an explicit `@intrinsic`
/// declaration. This deliberately does not resolve ordinary call spellings.
pub fn resolveExplicit(name: []const u8) ?Id {
    for (definitions) |candidate| {
        const intrinsic_name = candidate.intrinsic_name orelse continue;
        if (std.mem.eql(u8, name, intrinsic_name)) return candidate.id;
    }
    return null;
}

pub const ModuleCapability = enum {
    declare_concurrency_sendable,
    trusted_isolated_extern,
    trusted_internal_abi,
};

pub fn moduleHasCapability(module_name: []const u8, capability: ModuleCapability) bool {
    return switch (capability) {
        .declare_concurrency_sendable => moduleInNamespace(module_name, "std") or moduleInNamespace(module_name, "core"),
        .trusted_isolated_extern => std.mem.eql(u8, module_name, "std.sync"),
        .trusted_internal_abi => moduleInNamespace(module_name, "std"),
    };
}

fn moduleInNamespace(module_name: []const u8, namespace: []const u8) bool {
    if (std.mem.eql(u8, module_name, namespace)) return true;
    return module_name.len > namespace.len and
        std.mem.startsWith(u8, module_name, namespace) and
        module_name[namespace.len] == '.';
}

/// Resolve an already-bound declaration. This is the authoritative lookup
/// after ordinary name resolution has established the declaration owner.
pub fn resolveDeclaration(module_name: []const u8, owner: ?[]const u8, name: []const u8) ?Id {
    for (definitions) |candidate| {
        const candidate_module = candidate.module_name orelse continue;
        if (!std.mem.eql(u8, module_name, candidate_module)) continue;
        if (!optionalEql(owner, candidate.owner)) continue;
        if (std.mem.eql(u8, name, candidate.name)) return candidate.id;
    }
    return null;
}

pub fn isPrint(id: Id) bool {
    return id == .builtin_print or id == .builtin_println or id == .builtin_eprint or id == .builtin_eprintln;
}

pub fn displayName(id: Id) []const u8 {
    const candidate = definition(id);
    return candidate.name;
}

fn callOwner(candidate: Definition) ?[]const u8 {
    return candidate.owner orelse candidate.module_name;
}

fn optionalEql(left: ?[]const u8, right: ?[]const u8) bool {
    if (left == null or right == null) return left == null and right == null;
    return std.mem.eql(u8, left.?, right.?);
}

test "registry covers every intrinsic identity exactly once" {
    try std.testing.expectEqual(@typeInfo(Id).@"enum".field_names.len, definitions.len);
    for (definitions, 0..) |candidate, i| {
        try std.testing.expectEqual(i, @backingInt(candidate.id));
        for (definitions[i + 1 ..]) |other| {
            try std.testing.expect(candidate.id != other.id);
            try std.testing.expect(
                candidate.category == .language_syntax or
                    other.category == .language_syntax or
                    !optionalEql(callOwner(candidate), callOwner(other)) or
                    !std.mem.eql(u8, candidate.name, other.name) or
                    candidate.category == .hosted_primitive or
                    other.category == .hosted_primitive,
            );
        }
    }
}

test "declaration resolution excludes hosted native primitives" {
    try std.testing.expectEqual(Id.sync_share, resolveDeclaration("std.sync", null, "sync_share").?);
    try std.testing.expectEqual(Id.task_group_spawn, resolveDeclaration("std.thread", null, "group_spawn_impl").?);
    try std.testing.expect(resolveDeclaration("std.sync", null, "share_boxed") == null);
    try std.testing.expect(resolveDeclaration("std.own", null, "arc_new_boxed") == null);
    try std.testing.expect(resolveDeclaration("std.thread", null, "spawn_boxed") == null);
    try std.testing.expect(resolveDeclaration("app.sync", null, "sync_share") == null);
}

test "explicit intrinsic names are declaration identities" {
    try std.testing.expectEqual(Id.value_eq, resolveExplicit("value.eq").?);
    try std.testing.expectEqual(Id.sync_share, resolveExplicit("sync_share").?);
    try std.testing.expectEqual(Id.arc_new, resolveExplicit("arc_new").?);
    try std.testing.expectEqual(Id.slice_swap, resolveExplicit("slice_swap").?);
    try std.testing.expectEqual(Id.spawn, resolveExplicit("spawn").?);
    try std.testing.expectEqual(Id.task_group_spawn, resolveExplicit("task_group_spawn").?);
    try std.testing.expectEqual(Id.task_group_spawn_context, resolveExplicit("task_group_spawn_context").?);
    try std.testing.expectEqual(Id.task_context_spawn, resolveExplicit("task_context_spawn").?);
    try std.testing.expectEqual(Id.task_result_take, resolveExplicit("task_result_take").?);
    try std.testing.expectEqual(Id.owned_from_raw, resolveExplicit("owned_from_raw").?);
    try std.testing.expectEqual(Id.interpolate, resolveExplicit("interpolate").?);
    try std.testing.expectEqual(Id.interpolate_into, resolveExplicit("interpolate_into").?);
    try std.testing.expect(resolveExplicit("slice.swap") == null);
}

test "ownership adoption remains a free intrinsic" {
    try std.testing.expectEqual(Id.owned_from_raw, resolveExplicit("owned_from_raw").?);
}

test "syntax roles and module capabilities are centralized" {
    try std.testing.expectEqual(Id.syntax_index_set, resolveSyntaxRole(.index_set).?);
    try std.testing.expect(resolveSyntaxRole(null) == null);
    try std.testing.expect(moduleHasCapability("std.sync", .trusted_isolated_extern));
    try std.testing.expect(!moduleHasCapability("std.thread", .trusted_isolated_extern));
    try std.testing.expect(moduleHasCapability("core.alloc", .declare_concurrency_sendable));
}
