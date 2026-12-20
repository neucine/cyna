const std = @import("std");
const common = @import("common.zig");
const descriptor_emission = @import("descriptor_emission.zig");
const emitter = @import("emitter.zig");
const backend_support = @import("../support.zig");
const lir = @import("../../lower/lir.zig");

pub const Error = common.Error;

/// Render the host-performance facts the compiler currently carries into LIR
/// and LLVM. This is a diagnostic: it names what is proved and what falls back
/// to a descriptor or an out-of-line call, so a gap can be explained without
/// guessing from timings alone.
pub fn dumpFacts(
    allocator: std.mem.Allocator,
    writer: anytype,
    module: lir.Module,
    target_cpu: ?[]const u8,
    optimized: bool,
) Error!void {
    var reachability = try backend_support.analyzeReachability(allocator, module);
    defer reachability.deinit(allocator);

    var incoming_calls: std.StringHashMapUnmanaged(u32) = .empty;
    defer incoming_calls.deinit(allocator);
    var reachable: usize = 0;
    for (module.functions, 0..) |function, i| {
        if (!reachability.functionIsReachable(i)) continue;
        reachable += 1;
        for (function.blocks) |block| {
            for (block.instructions) |inst| {
                switch (inst.data) {
                    .call => |call| {
                        const gop = try incoming_calls.getOrPut(allocator, call.name);
                        if (!gop.found_existing) gop.value_ptr.* = 0;
                        gop.value_ptr.* += 1;
                    },
                    else => {},
                }
            }
        }
    }

    var single_call_names = try emitter.collectSingleCallSiteNames(allocator, module, reachability, optimized);
    defer single_call_names.deinit(allocator);

    // A call into an extern body is the point where Cyna stops promising what
    // the callee does. LLVM can still infer memory effects for the caller only
    // along paths that do not reach one of these calls.
    var defined_names: std.StringHashMapUnmanaged(bool) = .empty;
    defer defined_names.deinit(allocator);
    for (module.functions) |function| {
        try defined_names.put(allocator, function.abi_name orelse function.name, function.is_extern);
    }

    var helper_uses = try descriptor_emission.collectHelperUseCounts(allocator, module, reachability);
    defer {
        var it = helper_uses.keyIterator();
        while (it.next()) |key| allocator.free(key.*);
        helper_uses.deinit(allocator);
    }
    var single_use_helpers: usize = 0;
    var multi_use_helpers: usize = 0;
    var helper_it = helper_uses.iterator();
    while (helper_it.next()) |entry| {
        if (entry.value_ptr.* <= 1) single_use_helpers += 1 else multi_use_helpers += 1;
    }

    try writer.writeAll("# Cyna host fact dump\n");
    try writer.print("target_cpu: {s}\n", .{target_cpu orelse "default"});
    try writer.print("functions: {d} reachable / {d} total\n", .{ reachable, module.functions.len });
    try writer.print("descriptor_helpers: {d} single-use / {d} multi-use\n", .{ single_use_helpers, multi_use_helpers });
    try writer.writeAll("legend: plain=direct load/store, descriptor=generated callback, pending=ownership move/cleanup\n\n");

    for (module.functions, 0..) |function, i| {
        if (!reachability.functionIsReachable(i) or function.is_extern) continue;
        const info = try common.buildValueInfo(allocator, module, function);
        defer common.deinitValueInfo(allocator, info);

        var readonly_params: usize = 0;
        for (function.params) |param| {
            if (param.read_only) readonly_params += 1;
        }
        var plain_copies: usize = 0;
        var descriptor_copies: usize = 0;
        var plain_drops: usize = 0;
        var descriptor_drops: usize = 0;
        var calls: usize = 0;
        var unknown_calls: usize = 0;
        for (function.blocks) |block| {
            for (block.instructions) |inst| {
                switch (inst.data) {
                    .dense_copy, .sparse_copy => |value| {
                        const ty = info[value.lhs].ty orelse continue;
                        if (lir.typeHasPlainCopy(module, copyElementType(module, ty))) plain_copies += 1 else descriptor_copies += 1;
                    },
                    .dense_drop, .sparse_drop => |value| {
                        const ty = info[value.lhs].ty orelse continue;
                        if (lir.typeHasPlainCopy(module, copyElementType(module, ty))) plain_drops += 1 else descriptor_drops += 1;
                    },
                    .call => |call| {
                        calls += 1;
                        if (defined_names.get(call.name)) |is_extern| {
                            if (is_extern) unknown_calls += 1;
                        } else {
                            unknown_calls += 1;
                        }
                    },
                    else => {},
                }
            }
        }

        const name = function.abi_name orelse function.name;
        const incoming = incoming_calls.get(name) orelse 0;
        const inlined = single_call_names.contains(name);
        try writer.print(
            "fn {s}: params={d} readonly={d} calls={d} unknown_calls={d} incoming={d} plain_copies={d} descriptor_copies={d} plain_drops={d} descriptor_drops={d} single_call_site={s} alwaysinline={s}\n",
            .{
                name,
                function.params.len,
                readonly_params,
                calls,
                unknown_calls,
                incoming,
                plain_copies,
                descriptor_copies,
                plain_drops,
                descriptor_drops,
                if (incoming == 1) "yes" else "no",
                if (inlined) "yes" else "no",
            },
        );
    }
}

fn copyElementType(module: lir.Module, ty: lir.TypeId) lir.TypeId {
    return switch (module.types[ty]) {
        .dense_array => |item_ty| item_ty,
        .sparse_array => |item_ty| item_ty,
        else => ty,
    };
}
