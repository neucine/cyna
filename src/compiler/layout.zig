const lir = @import("lower/lir.zig");

pub const SizeAlign = struct {
    size: usize,
    abi_align: usize,
};

pub const ResultLayout = struct {
    ok: SizeAlign,
    err: SizeAlign,
    ok_offset: usize,
    err_offset: usize,
    trace_offset: usize,
    trace_size: usize,
    size_align: SizeAlign,
};

pub fn resultLayout(module: lir.Module, result_ty: lir.ResultType) ResultLayout {
    const ok = typeSizeAlign(module, result_ty.ok);
    const err = typeSizeAlign(module, result_ty.err);
    const ok_offset = alignUp(1, ok.abi_align);
    const err_offset = alignUp(ok_offset + ok.size, err.abi_align);
    const handle_align = module.target_abi.ptrSize();
    const trace_offset = alignUp(err_offset + err.size, handle_align);
    const trace_size = handle_align + 8;
    const max_align = @max(handle_align, @max(ok.abi_align, err.abi_align));
    return .{
        .ok = ok,
        .err = err,
        .ok_offset = ok_offset,
        .err_offset = err_offset,
        .trace_offset = trace_offset,
        .trace_size = trace_size,
        .size_align = .{
            .size = alignUp(trace_offset + trace_size, max_align),
            .abi_align = max_align,
        },
    };
}

pub fn typeSizeAlign(module: lir.Module, ty: lir.TypeId) SizeAlign {
    return switch (module.types[ty]) {
        .void => .{ .size = 0, .abi_align = 1 },
        .bool => .{ .size = 1, .abi_align = 1 },
        .vector => |value| blk: {
            const bytes = value.bits * value.lanes / 8;
            break :blk .{ .size = bytes, .abi_align = @min(16, bytes) };
        },
        .mask => |lanes| .{ .size = @max(1, lanes / 8), .abi_align = @max(1, lanes / 8) },
        .int => |int_ty| blk: {
            const bytes = @max(@as(usize, 1), @as(usize, @intCast(int_ty.bits / 8)));
            break :blk .{ .size = bytes, .abi_align = bytes };
        },
        .float => |float_ty| blk: {
            const bytes = @max(@as(usize, 1), @as(usize, @intCast(float_ty.bits / 8)));
            break :blk .{ .size = bytes, .abi_align = bytes };
        },
        .string => .{ .size = 16, .abi_align = 8 },
        .pointer => .{ .size = module.target_abi.ptrSize(), .abi_align = module.target_abi.ptrSize() },
        .dense_array => .{ .size = module.target_abi.ptrSize() + 16, .abi_align = module.target_abi.ptrSize() },
        .sparse_array => .{ .size = (module.target_abi.ptrSize() * 2) + 16, .abi_align = module.target_abi.ptrSize() },
        .array => |array_ty| blk: {
            const elem_sa = typeSizeAlign(module, array_ty.elem);
            break :blk .{
                .size = elem_sa.size * array_ty.len,
                .abi_align = elem_sa.abi_align,
            };
        },
        .slice => .{ .size = module.target_abi.ptrSize() + 8, .abi_align = module.target_abi.ptrSize() },
        .optional => |payload_ty| blk: {
            const payload_sa = typeSizeAlign(module, payload_ty);
            const payload_offset = alignUp(@as(usize, 1), payload_sa.abi_align);
            const max_align = @max(@as(usize, 1), payload_sa.abi_align);
            break :blk .{
                .size = alignUp(payload_offset + payload_sa.size, max_align),
                .abi_align = max_align,
            };
        },
        .result => |result_ty| resultLayout(module, result_ty).size_align,
        .@"struct" => |struct_ty| blk: {
            if (struct_ty.is_packed) {
                const bytes = @max(@as(usize, 1), @divFloor(@as(usize, struct_ty.packed_bits) + 7, 8));
                break :blk .{ .size = bytes, .abi_align = 1 };
            }
            var offset: usize = 0;
            var max_align: usize = 1;
            for (struct_ty.fields) |field| {
                const field_sa = typeSizeAlign(module, field.ty);
                offset = alignUp(offset, field_sa.abi_align);
                offset += field_sa.size;
                max_align = @max(max_align, field_sa.abi_align);
            }
            break :blk .{ .size = alignUp(offset, max_align), .abi_align = max_align };
        },
        .@"union" => |union_ty| blk: {
            var offset: usize = 8;
            var max_align: usize = 8;
            for (union_ty.payloads) |payload_ty| {
                const field_sa = if (payload_ty) |field_ty|
                    typeSizeAlign(module, field_ty)
                else
                    SizeAlign{ .size = 1, .abi_align = 1 };
                offset = alignUp(offset, field_sa.abi_align);
                offset += field_sa.size;
                max_align = @max(max_align, field_sa.abi_align);
            }
            break :blk .{ .size = alignUp(offset, max_align), .abi_align = max_align };
        },
    };
}

pub fn alignUp(value: usize, alignment: usize) usize {
    const mask = alignment - 1;
    return (value + mask) & ~mask;
}
