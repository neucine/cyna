const std = @import("std");
const abi = @import("abi.zig");
const common = @import("common.zig");
const instruction_emission = @import("instruction_emission.zig");
const llvm_support = @import("support.zig");
const types = @import("types.zig");
const lir = @import("../../lower/lir.zig");

pub const Error = common.Error;

pub const DebugInfo = struct {
    subprogram_id: u32 = 0,
    location_id: u32 = 0,
    variables: bool = false,
    optimized: bool = false,
};

pub const BindingMetadata = struct {
    scope: u32,
    variable: u32,
    scalar: u32,
    location: u32,

    pub const count = 4;

    pub fn init(function: lir.Function, location_id: u32, index: usize) BindingMetadata {
        const base = location_id + 1 + @as(u32, @intCast(function.locations.len + index * count));
        return .{ .scope = base, .variable = base + 1, .scalar = base + 2, .location = base + 3 };
    }
};

const LocationRange = struct {
    start: usize,
    end: usize,
    location: lir.LocationId,
};

pub fn emitFunction(
    allocator: std.mem.Allocator,
    writer: anytype,
    module: lir.Module,
    function: lir.Function,
    string_literals: []const llvm_support.StringLiteral,
    debug: DebugInfo,
    loop_vectorize: bool,
    target_cpu: ?[]const u8,
    force_inline: bool,
    next_metadata_id: *u32,
    loop_metadata: *std.ArrayListUnmanaged(u8),
) Error!void {
    const return_ty = if (abi.isEntryResult(module, function))
        try allocator.dupe(u8, "i32")
    else
        try abi.returnType(allocator, module, function, function.return_type);
    defer allocator.free(return_ty);

    if (function.is_extern) {
        try writer.print("declare {s} ", .{return_ty});
        try common.writeAtName(writer, function.abi_name orelse function.name);
        try writer.writeByte('(');
    } else {
        try writer.print("define {s} ", .{return_ty});
        try common.writeAtName(writer, function.abi_name orelse function.name);
        try writer.writeByte('(');
    }

    var first_param = true;
    if (!abi.isEntryResult(module, function) and try abi.needsIndirectReturn(module, function, function.return_type)) {
        const indirect_return_ty = if (abi.usesCallableBoundary(function))
            try abi.callableBoundaryTypeOrSemantic(allocator, module, function.return_type)
        else
            try types.llvmScalarType(allocator, module, function.return_type);
        defer allocator.free(indirect_return_ty);
        if (function.calling_convention == .cyna) {
            try writer.print("ptr noalias sret({s}) %retptr", .{indirect_return_ty});
        } else {
            try writer.print("ptr sret({s}) %retptr", .{indirect_return_ty});
        }
        first_param = false;
    }

    for (function.params, 0..) |param, i| {
        if (!first_param) try writer.writeAll(", ");
        first_param = false;
        const param_ty = try abi.paramType(allocator, module, function, param.ty);
        defer allocator.free(param_ty);
        if (try abi.indirectParamInfo(module, function, param.ty) != null) {
            if (module.target_abi.is_x86_64_sysv and abi.usesCallableBoundary(function)) {
                const byval_ty = try abi.callableBoundaryTypeOrSemantic(allocator, module, param.ty);
                defer allocator.free(byval_ty);
                try writer.print("ptr byval({s}) %abi_arg{}", .{ byval_ty, i });
            } else {
                try writer.print("{s} %abi_arg{}", .{ param_ty, i });
            }
            continue;
        }
        if (abi.needsExportValueBridge(function)) {
            if (try abi.publicCallableBoundaryType(allocator, module, param.ty)) |public_ty| {
                defer allocator.free(public_ty);
                try writeParamDecl(writer, param_ty, param.read_only, "abi_arg", i);
                continue;
            }
            switch (try abi.callableBoundaryShape(module, function, param.ty)) {
                .scalar_coercion => {
                    try writeParamDecl(writer, param_ty, param.read_only, "abi_arg", i);
                    continue;
                },
                else => {},
            }
        }
        try writeParamDecl(writer, param_ty, param.read_only, "arg", i);
    }
    if (abi.takesTraceContext(module, function)) {
        if (!first_param) try writer.writeAll(", ");
        try writer.writeAll("ptr %trace_context");
    }
    try writer.writeByte(')');

    if (!function.is_extern) try writer.writeAll(" nounwind");
    if (target_cpu) |cpu| {
        if (!function.is_extern) {
            try writer.print(" \"target-cpu\"=\"{s}\"", .{cpu});
        }
    }
    if (force_inline and !function.is_extern) try writer.writeAll(" alwaysinline");

    if (debug.subprogram_id != 0 and !function.is_extern) {
        try writer.print(" !dbg !{}", .{debug.subprogram_id});
    }

    if (function.is_extern) {
        try writer.writeByte('\n');
        return;
    }

    try writer.writeAll(" {\n");
    try instruction_emission.emitOwnershipTraceComments(writer, function);

    const info = try common.buildValueInfo(allocator, module, function);
    defer common.deinitValueInfo(allocator, info);
    var next_temp_id: u32 = @intCast(info.len);

    var body_writer = std.Io.Writer.Allocating.init(allocator);
    defer body_writer.deinit();
    const body = &body_writer.writer;
    var ranges: std.ArrayListUnmanaged(LocationRange) = .empty;
    defer ranges.deinit(allocator);
    var availability_index: usize = 0;
    for (function.blocks, 0..) |block, block_index| {
        try body.print("{s}:\n", .{block.name});
        if (block_index == function.entry) {
            try instruction_emission.emitFunctionParamAbiSetup(allocator, body, module, function, &next_temp_id);
            if (abi.needsLocalTraceContext(module, function)) {
                try body.writeAll("  %trace_context = call ptr @cyna_trace_new()\n");
            }
        }
        try emitDebugAvailabilityEvents(allocator, body, module, function, debug, block_index, 0, &availability_index);
        for (block.instructions, 0..) |inst, inst_index| {
            const start = body_writer.written().len;
            try instruction_emission.emitInstruction(allocator, body, module, function, info, inst, string_literals, &next_temp_id);
            const end = body_writer.written().len;
            if (debug.location_id != 0 and inst.location != .artificial and end > start)
                try ranges.append(allocator, .{ .start = start, .end = end, .location = inst.location });
            try emitDebugAvailabilityEvents(allocator, body, module, function, debug, block_index, @intCast(inst_index + 1), &availability_index);
        }
        try instruction_emission.emitCatchTraceExits(allocator, body, module, info, block.catch_exits, &next_temp_id);
        const loop_id = if (loop_vectorize and terminatorLoopsBack(block.terminator, block_index) and !loopHasFloatArithmetic(function, block.terminator, block_index))
            try appendLoopMetadata(allocator, loop_metadata, next_metadata_id)
        else
            null;
        const start = body_writer.written().len;
        try instruction_emission.emitTerminator(allocator, body, module, function, info, block.terminator, &next_temp_id, loop_id);
        if (debug.location_id != 0 and block.terminator_location != .artificial)
            try ranges.append(allocator, .{ .start = start, .end = body_writer.written().len, .location = block.terminator_location });
    }

    var lines = std.mem.splitScalar(u8, body_writer.written(), '\n');
    var entry_allocations_emitted = false;
    var range_index: usize = 0;
    while (lines.next()) |line| {
        if (line.len == 0 or isFixedStackAllocation(line)) continue;
        if (debug.location_id != 0 and std.mem.startsWith(u8, line, "  ") and !std.mem.startsWith(u8, line, "  ;") and !std.mem.startsWith(u8, line, "  #")) {
            const offset = @intFromPtr(line.ptr) - @intFromPtr(body_writer.written().ptr);
            while (range_index < ranges.items.len and ranges.items[range_index].end <= offset) range_index += 1;
            const location: lir.LocationId = if (range_index < ranges.items.len and ranges.items[range_index].start <= offset)
                ranges.items[range_index].location
            else
                .artificial;
            try writer.print("{s}, !dbg !{}\n", .{ line, debug.location_id + @backingInt(location) });
        } else {
            try writer.print("{s}\n", .{line});
        }
        if (!entry_allocations_emitted and std.mem.eql(u8, line[0 .. line.len - 1], function.blocks[function.entry].name) and line[line.len - 1] == ':') {
            var allocation_lines = std.mem.splitScalar(u8, body_writer.written(), '\n');
            while (allocation_lines.next()) |allocation| {
                if (isFixedStackAllocation(allocation)) try writer.print("{s}\n", .{allocation});
            }
            entry_allocations_emitted = true;
        }
    }
    try writer.writeAll("}\n");
}

fn emitDebugAvailabilityEvents(
    allocator: std.mem.Allocator,
    writer: anytype,
    module: lir.Module,
    function: lir.Function,
    debug: DebugInfo,
    block_index: usize,
    after_instruction: u32,
    availability_index: *usize,
) Error!void {
    if (!debug.variables or debug.location_id == 0) return;
    const block: lir.BlockId = @intCast(block_index);
    while (availability_index.* < function.debug_availability.len) {
        const event = function.debug_availability[availability_index.*];
        if (event.block != block or event.after_instruction != after_instruction) break;
        availability_index.* += 1;
        const local = function.locals[event.local];
        const binding = local.debug orelse continue;
        const ids = BindingMetadata.init(function, debug.location_id, event.local);
        const location = debug.location_id + @backingInt(event.location);
        if (event.available) {
            if (debug.optimized) {
                try writer.print("  #dbg_declare(ptr %v{}, !{}, !DIExpression(), !{})\n", .{ binding.address, ids.variable, location });
            } else {
                try writer.print("  #dbg_value(ptr %v{}, !{}, !DIExpression(DW_OP_deref), !{})\n", .{ binding.address, ids.variable, location });
            }
        } else {
            const llvm_ty = try types.llvmScalarType(allocator, module, local.ty);
            defer allocator.free(llvm_ty);
            try writer.print("  #dbg_value({s} poison, !{}, !DIExpression(), !{})\n", .{ llvm_ty, ids.variable, location });
        }
    }
}

fn writeParamDecl(writer: anytype, param_ty: []const u8, read_only: bool, prefix: []const u8, index: usize) !void {
    try writer.print("{s} ", .{param_ty});
    if (read_only and std.mem.eql(u8, param_ty, "ptr")) try writer.writeAll("readonly ");
    try writer.print("%{s}{}", .{ prefix, index });
}

fn terminatorLoopsBack(term: lir.Terminator, block_index: usize) bool {
    return switch (term) {
        .br => |target| target <= block_index,
        .cond_br => |branch| branch.then_block <= block_index or branch.else_block <= block_index,
        else => false,
    };
}

// Forcing vectorization of a floating-point reduction reassociates the adds,
// which changes results under Cyna's strict floating-point semantics. Keep
// the hint for integer and control-flow loops, and leave floating-point loops
// to the vectorizer's normal safety checks.
fn loopHasFloatArithmetic(function: lir.Function, term: lir.Terminator, block_index: usize) bool {
    const header = loopHeader(term, block_index) orelse return false;
    for (function.blocks[header .. block_index + 1]) |block| {
        for (block.instructions) |inst| {
            switch (inst.data) {
                .float_binop => return true,
                else => {},
            }
        }
    }
    return false;
}

fn loopHeader(term: lir.Terminator, block_index: usize) ?usize {
    return switch (term) {
        .br => |target| if (target <= block_index) target else null,
        .cond_br => |branch| blk: {
            var header: ?usize = null;
            if (branch.then_block <= block_index) header = branch.then_block;
            if (branch.else_block <= block_index and (header == null or branch.else_block < header.?)) {
                header = branch.else_block;
            }
            break :blk header;
        },
        else => null,
    };
}

fn appendLoopMetadata(
    allocator: std.mem.Allocator,
    loop_metadata: *std.ArrayListUnmanaged(u8),
    next_metadata_id: *u32,
) Error!u32 {
    const id = next_metadata_id.*;
    next_metadata_id.* += 3;
    const header = try std.fmt.allocPrint(allocator, "!{} = distinct !{{!{}, !{}, !{}}}\n", .{ id, id, id + 1, id + 2 });
    defer allocator.free(header);
    const vectorize = try std.fmt.allocPrint(allocator, "!{} = !{{!\"llvm.loop.vectorize.enable\", i1 true}}\n", .{id + 1});
    defer allocator.free(vectorize);
    const predicate = try std.fmt.allocPrint(allocator, "!{} = !{{!\"llvm.loop.vectorize.predicate.enable\", i1 true}}\n", .{id + 2});
    defer allocator.free(predicate);
    try loop_metadata.appendSlice(allocator, header);
    try loop_metadata.appendSlice(allocator, vectorize);
    try loop_metadata.appendSlice(allocator, predicate);
    return id;
}

fn isFixedStackAllocation(line: []const u8) bool {
    if (!std.mem.startsWith(u8, line, "  %v")) return false;
    const marker = " = alloca ";
    const offset = std.mem.indexOf(u8, line, marker) orelse return false;
    return std.mem.indexOfScalar(u8, line[offset + marker.len ..], '%') == null;
}
