const std = @import("std");
const ast = @import("../parser/ast.zig");

pub const SourceId = enum(u32) { _ };
pub const ModuleId = enum(u32) { _ };
pub const DeclId = enum(u32) { _ };
pub const BindingId = enum(u64) { _ };
pub const TemporaryId = enum(u64) { _ };
pub const GenericScopeId = enum(u32) { _ };
pub const GenericParamId = struct { scope: GenericScopeId, ordinal: u32 };
pub const SyntaxRole = ast.SyntaxRole;

pub const DeclKind = enum {
    global,
    function,
    type_alias,
    @"enum",
    @"union",
    protocol,
    protocol_method,
    @"struct",
};

pub const NativeProvider = enum {
    compiler_runtime,
    package_native_c,
};

pub const NativeAbi = enum {
    c,
};

pub const NativeSpec = struct {
    provider: NativeProvider,
    abi: NativeAbi = .c,
    symbol: ?[]const u8 = null,
};

/// How a callable declaration is implemented. The declaration's `DeclId` is
/// still the only call identity; these values are evidence attached to it.
pub const CallableDecl = union(enum) {
    source,
    intrinsic: u16,
    builtin_method: u16,
    native: NativeSpec,

    pub fn intrinsicCode(self: CallableDecl) ?u16 {
        return switch (self) {
            .intrinsic => |code| code,
            else => null,
        };
    }

    pub fn builtinMethodCode(self: CallableDecl) ?u16 {
        return switch (self) {
            .builtin_method => |code| code,
            else => null,
        };
    }
};

pub const Source = struct {
    path: []const u8,
};

pub const Module = struct {
    source: SourceId,
    name: []const u8,
};

pub const Decl = struct {
    module: ModuleId,
    owner: ?[]const u8,
    name: []const u8,
    kind: DeclKind,
    callable: ?CallableDecl = null,
    syntax_role: ?ast.SyntaxRole = null,
};

pub const RegisterError = error{
    DuplicateSource,
    DuplicateModule,
    DuplicateDecl,
    InvalidSource,
    InvalidModule,
    OutOfMemory,
};

/// Compilation-owned identity registry. Text is used only at its registration
/// and source-lookup boundary; successful resolution returns compact IDs.
pub const Registry = struct {
    allocator: std.mem.Allocator,
    sources: std.ArrayListUnmanaged(Source) = .empty,
    modules: std.ArrayListUnmanaged(Module) = .empty,
    decls: std.ArrayListUnmanaged(Decl) = .empty,
    source_by_path: std.StringHashMapUnmanaged(SourceId) = .empty,
    module_by_name: std.StringHashMapUnmanaged(ModuleId) = .empty,
    decl_by_key: std.HashMapUnmanaged(DeclQuery, DeclId, DeclQueryContext, std.hash_map.default_max_load_percentage) = .empty,

    pub fn init(allocator: std.mem.Allocator) Registry {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Registry) void {
        for (self.sources.items) |source_record| self.allocator.free(source_record.path);
        for (self.modules.items) |module_record| self.allocator.free(module_record.name);
        for (self.decls.items) |decl_record| {
            if (decl_record.owner) |owner| self.allocator.free(owner);
            self.allocator.free(decl_record.name);
        }
        self.source_by_path.deinit(self.allocator);
        self.module_by_name.deinit(self.allocator);
        self.decl_by_key.deinit(self.allocator);
        self.sources.deinit(self.allocator);
        self.modules.deinit(self.allocator);
        self.decls.deinit(self.allocator);
        self.* = undefined;
    }

    pub fn registerSource(self: *Registry, path: []const u8) RegisterError!SourceId {
        if (self.source_by_path.contains(path)) return error.DuplicateSource;
        const owned_path = try self.allocator.dupe(u8, path);
        errdefer self.allocator.free(owned_path);
        const id: SourceId = @fromBackingInt(@intCast(@as(u32, @intCast(self.sources.items.len))));
        try self.sources.append(self.allocator, .{ .path = owned_path });
        errdefer _ = self.sources.pop();
        try self.source_by_path.put(self.allocator, owned_path, id);
        return id;
    }

    /// Reserve registry storage before a batch of registrations. This keeps
    /// allocation points independent of hash-table growth order.
    pub fn reserve(self: *Registry, source_count: usize, module_count: usize, decl_count: usize) RegisterError!void {
        try self.sources.ensureTotalCapacity(self.allocator, source_count);
        try self.source_by_path.ensureTotalCapacity(self.allocator, @intCast(source_count));
        try self.modules.ensureTotalCapacity(self.allocator, module_count);
        try self.module_by_name.ensureTotalCapacity(self.allocator, @intCast(module_count));
        try self.decls.ensureTotalCapacity(self.allocator, decl_count);
        try self.decl_by_key.ensureTotalCapacity(self.allocator, @intCast(decl_count));
    }

    pub fn registerModule(self: *Registry, source_id: SourceId, name: []const u8) RegisterError!ModuleId {
        if (self.source(source_id) == null) return error.InvalidSource;
        if (self.module_by_name.contains(name)) return error.DuplicateModule;
        const owned_name = try self.allocator.dupe(u8, name);
        errdefer self.allocator.free(owned_name);
        const id: ModuleId = @fromBackingInt(@intCast(@as(u32, @intCast(self.modules.items.len))));
        try self.modules.append(self.allocator, .{ .source = source_id, .name = owned_name });
        errdefer _ = self.modules.pop();
        try self.module_by_name.put(self.allocator, owned_name, id);
        return id;
    }

    pub fn registerDecl(
        self: *Registry,
        module_id: ModuleId,
        owner: ?[]const u8,
        name: []const u8,
        kind: DeclKind,
    ) RegisterError!DeclId {
        return self.registerDeclWithMetadata(module_id, owner, name, kind, null, null);
    }

    pub fn registerDeclWithMetadata(
        self: *Registry,
        module_id: ModuleId,
        owner: ?[]const u8,
        name: []const u8,
        kind: DeclKind,
        callable: ?CallableDecl,
        syntax_role: ?ast.SyntaxRole,
    ) RegisterError!DeclId {
        if (self.module(module_id) == null) return error.InvalidModule;
        const query = DeclQuery{ .module = module_id, .owner = owner orelse "", .name = name, .kind = kind };
        if (self.decl_by_key.contains(query)) return error.DuplicateDecl;

        const owned_owner = if (owner) |value| try self.allocator.dupe(u8, value) else null;
        errdefer if (owned_owner) |value| self.allocator.free(value);
        const owned_name = try self.allocator.dupe(u8, name);
        errdefer self.allocator.free(owned_name);
        const id: DeclId = @fromBackingInt(@intCast(@as(u32, @intCast(self.decls.items.len))));
        try self.decls.append(self.allocator, .{
            .module = module_id,
            .owner = owned_owner,
            .name = owned_name,
            .kind = kind,
            .callable = callable,
            .syntax_role = syntax_role,
        });
        errdefer _ = self.decls.pop();
        try self.decl_by_key.put(self.allocator, .{ .module = module_id, .owner = owned_owner orelse "", .name = owned_name, .kind = kind }, id);
        return id;
    }

    pub fn source(self: *const Registry, id: SourceId) ?*const Source {
        const index: usize = @backingInt(id);
        if (index >= self.sources.items.len) return null;
        return &self.sources.items[index];
    }

    pub fn module(self: *const Registry, id: ModuleId) ?*const Module {
        const index: usize = @backingInt(id);
        if (index >= self.modules.items.len) return null;
        return &self.modules.items[index];
    }

    pub fn decl(self: *const Registry, id: DeclId) ?*const Decl {
        const index: usize = @backingInt(id);
        if (index >= self.decls.items.len) return null;
        return &self.decls.items[index];
    }

    pub fn findSource(self: *const Registry, path: []const u8) ?SourceId {
        return self.source_by_path.get(path);
    }

    pub fn findModule(self: *const Registry, name: []const u8) ?ModuleId {
        return self.module_by_name.get(name);
    }

    pub fn findDecl(
        self: *const Registry,
        module_id: ModuleId,
        owner: ?[]const u8,
        name: []const u8,
        kind: DeclKind,
    ) !?DeclId {
        return self.decl_by_key.get(.{ .module = module_id, .owner = owner orelse "", .name = name, .kind = kind });
    }
};

const DeclQuery = struct { module: ModuleId, owner: []const u8, name: []const u8, kind: DeclKind };

/// Hash declaration fields directly so lookup does not format a text key.
const DeclQueryContext = struct {
    pub fn hash(_: @This(), query: DeclQuery) u64 {
        var hasher = std.hash.Wyhash.init(0);
        const module_id: u32 = @backingInt(query.module);
        hasher.update(std.mem.asBytes(&module_id));
        const kind: u8 = @backingInt(query.kind);
        hasher.update(&.{kind});
        const owner_len: usize = query.owner.len;
        hasher.update(std.mem.asBytes(&owner_len));
        hasher.update(query.owner);
        const name_len: usize = query.name.len;
        hasher.update(std.mem.asBytes(&name_len));
        hasher.update(query.name);
        return hasher.final();
    }

    pub fn eql(_: @This(), a: DeclQuery, b: DeclQuery) bool {
        return a.module == b.module and a.kind == b.kind and
            std.mem.eql(u8, a.owner, b.owner) and std.mem.eql(u8, a.name, b.name);
    }
};

test "declaration lookup hashes structured keys without allocation" {
    const allocator = std.testing.allocator;
    for ([_]usize{ 0, 1, 16, 32, 48, 63, 64, 100, 1024 }) |len| {
        const owner = try allocator.alloc(u8, len);
        defer allocator.free(owner);
        @memset(owner, ':');
        const query = DeclQuery{ .module = @fromBackingInt(@intCast(123)), .owner = owner, .name = "name::λ", .kind = .function };
        const same = DeclQuery{ .module = query.module, .owner = owner, .name = "name::λ", .kind = .function };
        try std.testing.expectEqual((DeclQueryContext{}).hash(query), (DeclQueryContext{}).hash(same));
        try std.testing.expect((DeclQueryContext{}).eql(query, same));
        try std.testing.expect(!(DeclQueryContext{}).eql(query, .{ .module = query.module, .owner = owner, .name = "other", .kind = .function }));
    }
    var failing = std.testing.FailingAllocator.init(allocator, .{});
    var registry = Registry.init(failing.allocator());
    defer registry.deinit();
    const source = try registry.registerSource("main.cy");
    const module = try registry.registerModule(source, "main");
    const decl = try registry.registerDecl(module, "owner::λ", "run", .function);
    failing.fail_index = failing.alloc_index;
    try std.testing.expectEqual(decl, (try registry.findDecl(module, "owner::λ", "run", .function)).?);
    try std.testing.expect((try registry.findDecl(module, "owner::λ", "missing", .function)) == null);
    try std.testing.expect(!failing.has_induced_failure);
}

test "registry assigns distinct declaration identity across module and owner scopes" {
    var registry = Registry.init(std.testing.allocator);
    defer registry.deinit();

    const source_a = try registry.registerSource("a.cy");
    const source_b = try registry.registerSource("b.cy");
    const module_a = try registry.registerModule(source_a, "a");
    const module_b = try registry.registerModule(source_b, "b");

    const a_value = try registry.registerDecl(module_a, null, "value", .global);
    const b_value = try registry.registerDecl(module_b, null, "value", .global);
    const method = try registry.registerDecl(module_a, "Thing", "value", .function);

    try std.testing.expect(a_value != b_value);
    try std.testing.expect(a_value != method);
    try std.testing.expectEqual(a_value, (try registry.findDecl(module_a, null, "value", .global)).?);
    try std.testing.expectEqual(b_value, (try registry.findDecl(module_b, null, "value", .global)).?);
    try std.testing.expectEqual(method, (try registry.findDecl(module_a, "Thing", "value", .function)).?);
}

test "registry rejects duplicates and invalid parents" {
    var registry = Registry.init(std.testing.allocator);
    defer registry.deinit();

    const source = try registry.registerSource("main.cy");
    try std.testing.expectError(error.DuplicateSource, registry.registerSource("main.cy"));
    const module = try registry.registerModule(source, "main");
    try std.testing.expectError(error.DuplicateModule, registry.registerModule(source, "main"));
    _ = try registry.registerDecl(module, null, "run", .function);
    try std.testing.expectError(error.DuplicateDecl, registry.registerDecl(module, null, "run", .function));

    const invalid_source: SourceId = @fromBackingInt(@intCast(99));
    const invalid_module: ModuleId = @fromBackingInt(@intCast(99));
    try std.testing.expectError(error.InvalidSource, registry.registerModule(invalid_source, "bad"));
    try std.testing.expectError(error.InvalidModule, registry.registerDecl(invalid_module, null, "bad", .global));
}
