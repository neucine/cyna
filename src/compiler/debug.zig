const std = @import("std");
const layout = @import("layout.zig");
const lir = @import("lower/lir.zig");
const type_spelling = @import("type_spelling.zig");

pub const TypeId = u32;

pub const Encoding = enum {
    boolean,
    signed,
    unsigned,
    float,
};

pub const AggregateKind = enum {
    structure,
    string,
    slice,
    dense_array,
    sparse_array,
    optional,
    result,
    union_value,
    unsupported,
};

pub const Basic = struct {
    name: []const u8,
    size_bits: u32,
    encoding: Encoding,
};

pub const Pointer = struct {
    target: TypeId,
    size_bits: u32,
};

pub const Array = struct {
    name: []const u8,
    element: TypeId,
    len: usize,
    size_bits: u64,
    align_bits: u32,
};

pub const Vector = struct {
    element: TypeId,
    lanes: u32,
    size_bits: u64,
    align_bits: u32,
};

pub const Mask = struct {
    bit: TypeId,
    lanes: u32,
    size_bits: u64,
    align_bits: u32,
};

pub const Field = struct {
    name: []const u8,
    ty: TypeId,
    bit_offset: u64,
    bit_size: ?u32 = null,
    is_bitfield: bool = false,
};

pub const HiddenField = struct {
    name: []const u8,
    bit_offset: u64,
    bit_size: u64,
};

pub const Aggregate = struct {
    name: []const u8,
    kind: AggregateKind,
    size_bits: u64,
    align_bits: u32,
    fields: []const Field,
    hidden_fields: []const HiddenField = &.{},
};

pub const EnumCase = struct {
    name: []const u8,
    value: i64,
};

pub const Enumeration = struct {
    name: []const u8,
    base: TypeId,
    size_bits: u32,
    cases: []const EnumCase,
};

pub const Type = union(enum) {
    void,
    basic: Basic,
    pointer: Pointer,
    array: Array,
    vector: Vector,
    mask: Mask,
    aggregate: Aggregate,
    enumeration: Enumeration,
};

pub const Model = struct {
    arena: std.heap.ArenaAllocator,
    types: []const Type,
    lir_types: []const TypeId,

    pub fn deinit(self: *Model) void {
        self.arena.deinit();
        self.* = undefined;
    }

    pub fn forLir(self: Model, lir_ty: lir.TypeId) TypeId {
        return self.lir_types[lir_ty];
    }

    pub fn typeSizeBits(self: Model, ty: TypeId) u64 {
        return switch (self.types[ty]) {
            .void => 0,
            .basic => |value| value.size_bits,
            .pointer => |value| value.size_bits,
            .array => |value| value.size_bits,
            .vector => |value| value.size_bits,
            .mask => |value| value.size_bits,
            .aggregate => |value| value.size_bits,
            .enumeration => |value| value.size_bits,
        };
    }
};

const unset: TypeId = std.math.maxInt(TypeId);

const LirDisplayAdapter = struct {
    pub const Id = lir.TypeId;
    pub const Context = lir.Module;
    pub const Error = error{OutOfMemory};

    pub fn view(module: Context, scratch: std.mem.Allocator, lir_ty: Id) Error!type_spelling.Node(Id) {
        _ = scratch;
        return switch (module.types[lir_ty]) {
            .void => .{ .primitive = .void },
            .bool => .{ .primitive = .bool },
            .int => |int_ty| if (int_ty.debug_name) |name|
                .{ .nominal = .{ .name = name } }
            else
                .{ .integer = .{ .bits = int_ty.bits, .signed = int_ty.signed } },
            .float => |float_ty| .{ .float = .{ .bits = float_ty.bits, .format = float_ty.format, .domain = .fixed } },
            .vector => |value| .{ .vector = .{
                .lanes = value.lanes,
                .element = .{ .scalar = .{
                    .bits = @intCast(value.bits),
                    .signed = value.signed,
                } },
            } },
            .mask => |lanes| .{ .mask = lanes },
            .string => .{ .nominal = .{ .name = "string" } },
            .pointer => |pointee| .{ .raw = .{
                .target = pointee,
                .is_const = false,
                .is_volatile = false,
            } },
            .array => |array_ty| .{ .array = .{
                .len = .{ .value = array_ty.len },
                .item = array_ty.elem,
            } },
            .slice => |item| .{ .slice = .{ .item = item, .is_const = false } },
            .dense_array => |item| .{ .dense_array = item },
            .sparse_array => |item| .{ .sparse_array = item },
            .optional => |payload| .{ .optional = payload },
            .result => |result_ty| .{ .result = .{ .ok = result_ty.ok, .err = result_ty.err } },
            .@"struct" => |struct_ty| .{ .nominal = .{ .name = struct_ty.name } },
            .@"union" => |union_ty| .{ .nominal = .{ .name = union_ty.name } },
        };
    }
};

pub fn extraMetadataCount(ty: Type) u32 {
    return switch (ty) {
        .array => 2,
        .vector => 2,
        .mask => |value| if (value.lanes == 0) 0 else 1 + value.lanes,
        .aggregate => |value| if (value.fields.len == 0) 0 else 1 + @as(u32, @intCast(value.fields.len)),
        .enumeration => |value| if (value.cases.len == 0) 0 else 1 + @as(u32, @intCast(value.cases.len)),
        else => 0,
    };
}

pub fn build(backing_allocator: std.mem.Allocator, module: lir.Module) !Model {
    var arena = std.heap.ArenaAllocator.init(backing_allocator);
    errdefer arena.deinit();
    var builder = Builder{
        .allocator = arena.allocator(),
        .module = module,
    };
    builder.lir_types = try builder.allocator.alloc(TypeId, module.types.len);
    @memset(builder.lir_types, unset);
    for (0..module.types.len) |lir_ty| _ = try builder.resolve(@intCast(lir_ty));
    const types = try builder.types.toOwnedSlice(builder.allocator);
    return .{
        .arena = arena,
        .types = types,
        .lir_types = builder.lir_types,
    };
}

const Builder = struct {
    allocator: std.mem.Allocator,
    module: lir.Module,
    types: std.ArrayListUnmanaged(Type) = .empty,
    lir_types: []TypeId = &.{},
    u8_type: ?TypeId = null,
    i64_type: ?TypeId = null,
    bool_type: ?TypeId = null,

    fn resolve(self: *Builder, lir_ty: lir.TypeId) std.mem.Allocator.Error!TypeId {
        if (self.lir_types[lir_ty] != unset) return self.lir_types[lir_ty];
        const id: TypeId = @intCast(self.types.items.len);
        self.lir_types[lir_ty] = id;
        try self.types.append(self.allocator, .{ .aggregate = .{
            .name = "resolving",
            .kind = .unsupported,
            .size_bits = 0,
            .align_bits = 8,
            .fields = &.{},
        } });
        const built = try self.buildType(lir_ty);
        self.types.items[id] = built;
        return id;
    }

    fn buildType(self: *Builder, lir_ty: lir.TypeId) std.mem.Allocator.Error!Type {
        const size_align = layout.typeSizeAlign(self.module, lir_ty);
        return switch (self.module.types[lir_ty]) {
            .void => .void,
            .bool => .{ .basic = .{ .name = "bool", .size_bits = 8, .encoding = .boolean } },
            .int => |int_ty| self.buildInteger(int_ty),
            .float => |float_ty| .{ .basic = .{
                .name = try std.fmt.allocPrint(self.allocator, "{s}f{}", .{ if (float_ty.format == .bfloat) "b" else "", float_ty.bits }),
                .size_bits = float_ty.bits,
                .encoding = .float,
            } },
            .vector => |value| blk: {
                break :blk .{ .vector = .{
                    .element = try self.vectorElementType(value.bits, value.signed),
                    .lanes = @intCast(value.lanes),
                    .size_bits = @as(u64, size_align.size) * 8,
                    .align_bits = @as(u32, @intCast(size_align.abi_align * 8)),
                } };
            },
            .mask => |lanes| .{ .mask = .{
                .bit = try self.booleanType(),
                .lanes = @intCast(lanes),
                .size_bits = @as(u64, size_align.size) * 8,
                .align_bits = @as(u32, @intCast(size_align.abi_align * 8)),
            } },
            .string => self.buildHandle(lir_ty, .string, "string", &.{
                .{ .name = "bytes", .ty = try self.pointerType(try self.u8Type(), false) },
                .{ .name = "len", .ty = try self.i64Type() },
            }, size_align),
            .pointer => |pointee| .{ .pointer = .{
                .target = try self.resolve(pointee),
                .size_bits = self.module.target_abi.ptr_bits,
            } },
            .array => |array_ty| .{ .array = .{
                .name = try std.fmt.allocPrint(self.allocator, "[{}]{s}", .{
                    array_ty.len,
                    try self.label(array_ty.elem),
                }),
                .element = try self.resolve(array_ty.elem),
                .len = array_ty.len,
                .size_bits = @as(u64, size_align.size) * 8,
                .align_bits = @as(u32, @intCast(size_align.abi_align * 8)),
            } },
            .slice => |item| blk: {
                const name = try std.fmt.allocPrint(self.allocator, "[]{s}", .{try self.label(item)});
                break :blk try self.buildHandle(lir_ty, .slice, name, &.{
                    .{ .name = "ptr", .ty = try self.pointerType(try self.resolve(item), false) },
                    .{ .name = "len", .ty = try self.i64Type() },
                }, size_align);
            },
            .dense_array => |item| blk: {
                const name = try std.fmt.allocPrint(self.allocator, "[:]{s}", .{try self.label(item)});
                break :blk try self.buildHandle(lir_ty, .dense_array, name, &.{
                    .{ .name = "data", .ty = try self.pointerType(try self.resolve(item), false) },
                    .{ .name = "len", .ty = try self.i64Type() },
                    .{ .name = "capacity", .ty = try self.i64Type() },
                }, size_align);
            },
            .sparse_array => |item| blk: {
                const name = try std.fmt.allocPrint(self.allocator, "[;]{s}", .{try self.label(item)});
                break :blk try self.buildHandle(lir_ty, .sparse_array, name, &.{
                    .{ .name = "data", .ty = try self.pointerType(try self.resolve(item), false) },
                    .{ .name = "occupied", .ty = try self.pointerType(try self.u8Type(), false) },
                    .{ .name = "len", .ty = try self.i64Type() },
                    .{ .name = "capacity", .ty = try self.i64Type() },
                }, size_align);
            },
            .optional => |payload_ty| self.buildOptional(lir_ty, payload_ty),
            .result => |result_ty| self.buildResult(lir_ty, result_ty),
            .@"struct" => |struct_ty| self.buildStruct(lir_ty, struct_ty),
            .@"union" => |union_ty| self.buildUnion(lir_ty, union_ty),
        };
    }

    fn buildInteger(self: *Builder, int_ty: lir.IntType) !Type {
        const name = int_ty.debug_name orelse try std.fmt.allocPrint(self.allocator, "{s}{}", .{
            if (int_ty.signed) "i" else "u",
            int_ty.bits,
        });
        const encoding: Encoding = if (int_ty.signed) .signed else .unsigned;
        if (int_ty.debug_cases.len == 0) return .{ .basic = .{
            .name = name,
            .size_bits = int_ty.bits,
            .encoding = encoding,
        } };
        const base = try self.addType(.{ .basic = .{
            .name = try std.fmt.allocPrint(self.allocator, "{s}{}", .{
                if (int_ty.signed) "i" else "u",
                int_ty.bits,
            }),
            .size_bits = int_ty.bits,
            .encoding = encoding,
        } });
        const cases = try self.allocator.alloc(EnumCase, int_ty.debug_cases.len);
        for (int_ty.debug_cases, cases) |case, *out| out.* = .{ .name = case.name, .value = case.value };
        return .{ .enumeration = .{
            .name = name,
            .base = base,
            .size_bits = int_ty.bits,
            .cases = cases,
        } };
    }

    fn buildHandle(
        self: *Builder,
        lir_ty: lir.TypeId,
        kind: AggregateKind,
        name: []const u8,
        members: []const MemberSpec,
        size_align: layout.SizeAlign,
    ) !Type {
        _ = lir_ty;
        const fields = try self.layoutFields(members);
        const computed = try self.fieldsSizeAlign(fields);
        return .{ .aggregate = .{
            .name = name,
            .kind = kind,
            .size_bits = @max(@as(u64, size_align.size) * 8, computed.size_bits),
            .align_bits = @as(u32, @intCast(size_align.abi_align * 8)),
            .fields = fields,
        } };
    }

    fn buildOptional(self: *Builder, lir_ty: lir.TypeId, payload_ty: lir.TypeId) !Type {
        const payload_sa = layout.typeSizeAlign(self.module, payload_ty);
        const payload_offset = layout.alignUp(1, payload_sa.abi_align);
        const state_enum = try self.addTagEnum(
            try std.fmt.allocPrint(self.allocator, "?{s}.state", .{try self.label(payload_ty)}),
            &.{ .{ .name = "none", .value = 0 }, .{ .name = "some", .value = 1 } },
            1,
        );
        var fields: [2]Field = undefined;
        var count: usize = 0;
        fields[count] = .{
            .name = "state",
            .ty = state_enum,
            .bit_offset = 0,
            .bit_size = 8,
        };
        count += 1;
        if (self.module.types[payload_ty] != .void) {
            fields[count] = .{
                .name = "some",
                .ty = try self.resolve(payload_ty),
                .bit_offset = @as(u64, payload_offset) * 8,
                .bit_size = @as(u32, @intCast(payload_sa.size * 8)),
            };
            count += 1;
        }
        const size_align = layout.typeSizeAlign(self.module, lir_ty);
        return .{ .aggregate = .{
            .name = try std.fmt.allocPrint(self.allocator, "?{s}", .{try self.label(payload_ty)}),
            .kind = .optional,
            .size_bits = @as(u64, size_align.size) * 8,
            .align_bits = @as(u32, @intCast(size_align.abi_align * 8)),
            .fields = try self.allocator.dupe(Field, fields[0..count]),
        } };
    }

    fn buildResult(self: *Builder, lir_ty: lir.TypeId, result_ty: lir.ResultType) !Type {
        _ = lir_ty;
        const ok = self.module.types[result_ty.ok];
        const result_layout = layout.resultLayout(self.module, result_ty);

        const state_enum = try self.addTagEnum(
            try std.fmt.allocPrint(self.allocator, "{s}!{s}.state", .{
                try self.label(result_ty.ok),
                try self.label(result_ty.err),
            }),
            &.{ .{ .name = "ok", .value = 0 }, .{ .name = "err", .value = 1 } },
            1,
        );
        var fields: [3]Field = undefined;
        var count: usize = 0;
        fields[count] = .{
            .name = "state",
            .ty = state_enum,
            .bit_offset = 0,
            .bit_size = 8,
        };
        count += 1;
        if (ok != .void) {
            fields[count] = .{
                .name = "ok",
                .ty = try self.resolve(result_ty.ok),
                .bit_offset = @as(u64, result_layout.ok_offset) * 8,
                .bit_size = @as(u32, @intCast(result_layout.ok.size * 8)),
            };
            count += 1;
        }
        if (self.module.types[result_ty.err] != .void) {
            fields[count] = .{
                .name = "err",
                .ty = try self.resolve(result_ty.err),
                .bit_offset = @as(u64, result_layout.err_offset) * 8,
                .bit_size = @as(u32, @intCast(result_layout.err.size * 8)),
            };
            count += 1;
        }
        const hidden_fields = try self.allocator.alloc(HiddenField, 1);
        hidden_fields[0] = .{
            .name = "__trace",
            .bit_offset = @as(u64, result_layout.trace_offset) * 8,
            .bit_size = @as(u64, result_layout.trace_size) * 8,
        };
        return .{ .aggregate = .{
            .name = try std.fmt.allocPrint(self.allocator, "{s}!{s}", .{
                try self.label(result_ty.ok),
                try self.label(result_ty.err),
            }),
            .kind = .result,
            .size_bits = @as(u64, result_layout.size_align.size) * 8,
            .align_bits = @as(u32, @intCast(result_layout.size_align.abi_align * 8)),
            .fields = try self.allocator.dupe(Field, fields[0..count]),
            .hidden_fields = hidden_fields,
        } };
    }

    fn buildStruct(self: *Builder, lir_ty: lir.TypeId, struct_ty: lir.StructType) !Type {
        const fields = try self.allocator.alloc(Field, struct_ty.fields.len);
        if (struct_ty.is_packed) {
            for (struct_ty.fields, fields) |field, *out| out.* = .{
                .name = field.name,
                .ty = try self.resolve(field.ty),
                .bit_offset = field.bit_offset,
                .bit_size = field.bit_width,
                .is_bitfield = true,
            };
        } else {
            var offset: usize = 0;
            for (struct_ty.fields, fields) |field, *out| {
                const field_sa = layout.typeSizeAlign(self.module, field.ty);
                offset = layout.alignUp(offset, field_sa.abi_align);
                out.* = .{
                    .name = field.name,
                    .ty = try self.resolve(field.ty),
                    .bit_offset = @as(u64, offset) * 8,
                    .bit_size = @as(u32, @intCast(field_sa.size * 8)),
                };
                offset += field_sa.size;
            }
        }
        const size_align = layout.typeSizeAlign(self.module, lir_ty);
        return .{ .aggregate = .{
            .name = struct_ty.name,
            .kind = .structure,
            .size_bits = @as(u64, size_align.size) * 8,
            .align_bits = @as(u32, @intCast(size_align.abi_align * 8)),
            .fields = fields,
        } };
    }

    fn buildUnion(self: *Builder, lir_ty: lir.TypeId, union_ty: lir.UnionType) !Type {
        const tag_basic = try self.i64Type();
        const cases = try self.allocator.alloc(EnumCase, union_ty.payloads.len);
        for (union_ty.payloads, 0..) |_, index| cases[index] = .{
            .name = if (index < union_ty.case_names.len)
                union_ty.case_names[index]
            else
                try std.fmt.allocPrint(self.allocator, "case{}", .{index}),
            .value = @intCast(index),
        };
        const state_enum = try self.addEnumeration(
            try std.fmt.allocPrint(self.allocator, "{s}.tag", .{union_ty.name}),
            tag_basic,
            64,
            cases,
        );
        var fields = std.ArrayListUnmanaged(Field).empty;
        try fields.append(self.allocator, .{
            .name = "state",
            .ty = state_enum,
            .bit_offset = 0,
            .bit_size = 64,
        });
        var offset: usize = 8;
        var max_align: usize = 8;
        for (union_ty.payloads, 0..) |payload_ty, index| {
            const field_sa = if (payload_ty) |field_ty|
                layout.typeSizeAlign(self.module, field_ty)
            else
                layout.SizeAlign{ .size = 1, .abi_align = 1 };
            offset = layout.alignUp(offset, field_sa.abi_align);
            if (payload_ty) |field_ty| try fields.append(self.allocator, .{
                .name = cases[index].name,
                .ty = try self.resolve(field_ty),
                .bit_offset = @as(u64, offset) * 8,
                .bit_size = @as(u32, @intCast(field_sa.size * 8)),
            });
            offset += field_sa.size;
            max_align = @max(max_align, field_sa.abi_align);
        }
        const size_align = layout.typeSizeAlign(self.module, lir_ty);
        return .{ .aggregate = .{
            .name = union_ty.name,
            .kind = .union_value,
            .size_bits = @as(u64, size_align.size) * 8,
            .align_bits = @as(u32, @intCast(size_align.abi_align * 8)),
            .fields = try fields.toOwnedSlice(self.allocator),
        } };
    }

    fn addTagEnum(self: *Builder, name: []const u8, cases: []const EnumCase, size_bytes: u32) !TypeId {
        const base = try self.addType(.{ .basic = .{
            .name = if (size_bytes == 1) "u8" else "u64",
            .size_bits = size_bytes * 8,
            .encoding = if (size_bytes == 1) .unsigned else .signed,
        } });
        const owned = try self.allocator.dupe(EnumCase, cases);
        return self.addEnumeration(name, base, size_bytes * 8, owned);
    }

    fn addEnumeration(self: *Builder, name: []const u8, base: TypeId, size_bits: u32, cases: []const EnumCase) !TypeId {
        return self.addType(.{ .enumeration = .{
            .name = name,
            .base = base,
            .size_bits = size_bits,
            .cases = cases,
        } });
    }

    fn pointerType(self: *Builder, target: TypeId, is_const: bool) !TypeId {
        _ = is_const;
        return self.addType(.{ .pointer = .{
            .target = target,
            .size_bits = self.module.target_abi.ptr_bits,
        } });
    }

    fn u8Type(self: *Builder) !TypeId {
        if (self.u8_type) |id| return id;
        const id = try self.addType(.{ .basic = .{
            .name = "u8",
            .size_bits = 8,
            .encoding = .unsigned,
        } });
        self.u8_type = id;
        return id;
    }

    fn i64Type(self: *Builder) !TypeId {
        if (self.i64_type) |id| return id;
        const id = try self.addType(.{ .basic = .{
            .name = "i64",
            .size_bits = 64,
            .encoding = .signed,
        } });
        self.i64_type = id;
        return id;
    }

    fn booleanType(self: *Builder) !TypeId {
        if (self.bool_type) |id| return id;
        const id = try self.addType(.{ .basic = .{
            .name = "bool",
            .size_bits = 8,
            .encoding = .boolean,
        } });
        self.bool_type = id;
        return id;
    }

    fn vectorElementType(self: *Builder, bits: usize, signed: ?bool) !TypeId {
        if (signed) |is_signed| {
            return self.addType(try self.buildInteger(.{
                .bits = @intCast(bits),
                .signed = is_signed,
            }));
        }
        return self.addType(.{ .basic = .{
            .name = try std.fmt.allocPrint(self.allocator, "f{}", .{bits}),
            .size_bits = @intCast(bits),
            .encoding = .float,
        } });
    }

    fn layoutFields(self: *Builder, members: []const MemberSpec) ![]const Field {
        const fields = try self.allocator.alloc(Field, members.len);
        var offset: usize = 0;
        for (members, fields) |member, *out| {
            const field_sa = self.debugSizeAlign(member.ty);
            offset = layout.alignUp(offset, field_sa.abi_align);
            out.* = .{
                .name = member.name,
                .ty = member.ty,
                .bit_offset = @as(u64, offset) * 8,
                .bit_size = @as(u32, @intCast(field_sa.size * 8)),
            };
            offset += field_sa.size;
        }
        return fields;
    }

    fn debugSizeAlign(self: *Builder, ty: TypeId) layout.SizeAlign {
        return switch (self.types.items[ty]) {
            .void => .{ .size = 0, .abi_align = 1 },
            .basic => |value| blk: {
                const bytes = @max(@as(usize, 1), @as(usize, @intCast(value.size_bits / 8)));
                break :blk .{ .size = bytes, .abi_align = bytes };
            },
            .pointer => |value| blk: {
                const bytes = @max(@as(usize, 1), @as(usize, @intCast(value.size_bits / 8)));
                break :blk .{ .size = bytes, .abi_align = bytes };
            },
            .array => |value| .{
                .size = @intCast(value.size_bits / 8),
                .abi_align = @max(@as(usize, 1), @as(usize, @intCast(value.align_bits / 8))),
            },
            .vector => |value| .{
                .size = @intCast(value.size_bits / 8),
                .abi_align = @max(@as(usize, 1), @as(usize, @intCast(value.align_bits / 8))),
            },
            .mask => |value| .{
                .size = @intCast(value.size_bits / 8),
                .abi_align = @max(@as(usize, 1), @as(usize, @intCast(value.align_bits / 8))),
            },
            .aggregate => |value| .{
                .size = @intCast(value.size_bits / 8),
                .abi_align = @max(@as(usize, 1), @as(usize, @intCast(value.align_bits / 8))),
            },
            .enumeration => |value| blk: {
                const bytes = @max(@as(usize, 1), @as(usize, @intCast((value.size_bits + 7) / 8)));
                break :blk .{ .size = bytes, .abi_align = bytes };
            },
        };
    }

    const FieldsSize = struct {
        size_bits: u64,
    };

    fn fieldsSizeAlign(self: *Builder, fields: []const Field) !FieldsSize {
        _ = self;
        var end: u64 = 0;
        for (fields) |field| {
            const bits = field.bit_size orelse continue;
            end = @max(end, field.bit_offset + bits);
        }
        return .{ .size_bits = (end + 7) & ~@as(u64, 7) };
    }

    fn label(self: *Builder, lir_ty: lir.TypeId) ![]const u8 {
        return type_spelling.Formatter(LirDisplayAdapter).format(
            self.allocator,
            self.module,
            lir_ty,
            .debug,
        );
    }

    fn addType(self: *Builder, ty: Type) !TypeId {
        const id: TypeId = @intCast(self.types.items.len);
        try self.types.append(self.allocator, ty);
        return id;
    }

    const MemberSpec = struct {
        name: []const u8,
        ty: TypeId,
    };
};
