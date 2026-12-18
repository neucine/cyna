const std = @import("std");
const helpers = @import("../helpers.zig");
const operations = @embedFile("simd_operations.cy") ++ "\n";

test "SIMD numeric covers complete slices and leaves adjacent elements untouched" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "numeric_kernel.cy", operations ++ @embedFile("numeric_kernel.cy"), 0);
}

test "SIMD numeric rejects uneven slices and inverted clamp bounds" {
    const setup = operations ++
        \\fn main(): i32 {
        \\    var output: [2]f32 = [0.0, 0.0];
        \\    const input: [2]f32 = [1.0, 2.0];
    ;
    const finish = " return 0; }";
    try helpers.expectNativeFailure(std.testing.allocator, "numeric_add.cy", setup ++ " add(output[..], input[..], input[0..1]);" ++ finish);
    try helpers.expectNativeFailure(std.testing.allocator, "numeric_dot.cy", setup ++ " const result = dot(input[..], input[0..1]);" ++ finish);
    try helpers.expectNativeFailure(std.testing.allocator, "numeric_clamp.cy", setup ++ " clamp(output[..], 2.0, 1.0);" ++ finish);
}

test "SIMD arithmetic and masked selection agree with scalar lanes" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "simd_kernel.cy", @embedFile("simd_kernel.cy"), 0);
}

test "SIMD comparisons preserve lane order and equality" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "simd_compare.cy",
        \\import std.simd;
        \\fn check(condition: mask<4>, expected: [4]f32): bool {
        \\    var actual: [4]f32 = [0.0, 0.0, 0.0, 0.0];
        \\    simd.store(actual[..], 0, simd.select(condition, simd.splat<f32, 4>(1.0), simd.splat<f32, 4>(0.0)));
        \\    return actual[0] == expected[0] and actual[1] == expected[1] and
        \\        actual[2] == expected[2] and actual[3] == expected[3];
        \\}
        \\fn main(): i32 {
        \\    const data: [4]f32 = [1.0, 2.0, 3.0, 2.0];
        \\    const values: vector<f32, 4> = simd.load(data[..], 0);
        \\    const pivot: vector<f32, 4> = simd.splat(2.0);
        \\    if not check(values == pivot, [0.0, 1.0, 0.0, 1.0]) { return 1; }
        \\    if not check(values != pivot, [1.0, 0.0, 1.0, 0.0]) { return 2; }
        \\    if not check(values < pivot, [1.0, 0.0, 0.0, 0.0]) { return 3; }
        \\    if not check(values <= pivot, [1.0, 1.0, 0.0, 1.0]) { return 4; }
        \\    if not check(values > pivot, [0.0, 0.0, 1.0, 0.0]) { return 5; }
        \\    if not check(values >= pivot, [0.0, 1.0, 1.0, 1.0]) { return 6; }
        \\    return 0;
        \\}
    , 0);
}

test "SIMD masked memory handles tails, empty slices and noncontiguous masks" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_masked_memory.cy", @embedFile("vector_masked_memory.cy"), 0);
}

test "SIMD masked memory checks active lanes and the base index" {
    const setup =
        \\import std.simd;
        \\fn main(): i32 {
        \\    var data: [3]i32 = [1, 2, 3];
        \\    var mask: mask<4> = simd.tail_mask(1);
        \\    mask[3] = true;
    ;
    inline for ([_][]const u8{
        "const invalid = simd.masked_load(data[..], 0, mask, simd.splat<i32, 4>(0));",
        "simd.masked_store(data[..], 0, mask, simd.splat<i32, 4>(0));",
        "simd.masked_store(data[..], 3, simd.tail_mask<4>(1), simd.splat<i32, 4>(0));",
        "const invalid = simd.masked_load(data[..], 4, simd.tail_mask<4>(0), simd.splat<i32, 4>(0));",
    }) |statement| {
        try helpers.expectNativeFailure(std.testing.allocator, "masked_bounds.cy", setup ++ statement ++ " return 0; }");
    }
}

test "SIMD masked memory requires matching numeric vectors and writable destinations" {
    const setup =
        \\import std.simd;
        \\fn main(): i32 {
        \\    const data: [2]f32 = [1.0, 2.0];
    ;
    inline for ([_][]const u8{
        "simd.masked_store(data[..], 0, simd.tail_mask<2>(2), simd.splat<f32, 2>(0.0));",
        "const invalid = simd.masked_load(data[..], 0, simd.tail_mask<2>(2), simd.splat<f32, 4>(0.0));",
        "const invalid = simd.masked_load(data[..], 0, simd.tail_mask<2>(2), simd.splat<i32, 4>(0));",
        "const invalid = simd.masked_load(data[..], 0, simd.splat<f32, 2>(1.0), simd.splat<f32, 2>(0.0));",
        "const invalid = simd.tail_mask<3>(2);",
    }) |statement| {
        try helpers.expectLoadedSemanticFailed(std.testing.allocator, "masked_types.cy", setup ++ statement ++ " return 0; }");
    }
}

test "SIMD checked and fallible numeric casts preserve lane order" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_casts.cy", @embedFile("vector_casts.cy"), 0);
}

test "SIMD checked casts trap when one lane fails" {
    for ([_][]const u8{
        "const data: [4]i32 = [0, 1, 2, 256]; const result = simd.from_array(data) as vector<u8, 4>;",
        "const data: [2]f64 = [1.0, -1.0]; const result = simd.from_array(data) as vector<u32, 2>;",
        "const data: [2]u32 = [1, 16777217]; const result = simd.from_array(data) as vector<f32, 2>;",
        "const data: [2]f64 = [1.0, 0.1]; const result = simd.from_array(data) as vector<f32, 2>;",
    }) |body| {
        const source = try std.fmt.allocPrint(std.testing.allocator, "import std.simd; fn main(): i32 {{ {s} return 0; }}", .{body});
        defer std.testing.allocator.free(source);
        try helpers.expectNativeFailure(std.testing.allocator, "vector_cast_trap.cy", source);
    }
}

test "SIMD numeric casts reject shape changes, masks and reinterpretation" {
    for ([_][]const u8{
        "fn bad(value: vector<i32, 4>): vector<i16, 8> { return value as vector<i16, 8>; }",
        "fn bad(value: vector<i32, 4>): ?vector<i16, 2> { return value as? vector<i16, 2>; }",
        "fn bad(value: vector<bool, 4>): vector<i32, 4> { return value as vector<i32, 4>; }",
        "fn bad(value: vector<i32, 4>): vector<bool, 4> { return value as vector<bool, 4>; }",
        "fn bad(value: vector<i32, 4>): vector<f32, 4> { return value as~ vector<f32, 4>; }",
    }) |source| try helpers.expectSemanticFailed(std.testing.allocator, "vector_cast_bad.cy", source);
}

test "SIMD math preserves fused rounding, NaNs, signed zeros and integer signedness" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_math.cy", @embedFile("vector_math.cy"), 0);
}

test "SIMD abs traps on one signed minimum lane" {
    try helpers.expectNativeFailure(std.testing.allocator, "abs_overflow.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    var values = simd.splat<i8, 4>(1);
        \\    values[3] = -128;
        \\    const invalid = simd.abs(values);
        \\    return 0;
        \\}
    );
}

test "SIMD math rejects unsupported types and mismatched shapes" {
    for ([_][]const u8{
        "simd.sqrt(values)",
        "simd.mul_add(values, values, values)",
        "simd.abs(values == values)",
        "simd.min(values, simd.splat<u32, 4>(1))",
        "simd.max(values, simd.splat<i32, 2>(1))",
        "simd.mul_add(simd.splat<f32, 4>(1.0), simd.splat<f32, 4>(2.0), simd.splat<f32, 8>(3.0))",
    }) |expression| {
        const source = try std.fmt.allocPrint(std.testing.allocator, "import std.simd; fn main(): i32 {{ const values: vector<i32, 4> = simd.splat(1); const invalid = {s}; return 0; }}", .{expression});
        defer std.testing.allocator.free(source);
        try helpers.expectLoadedSemanticFailed(std.testing.allocator, "math_bad.cy", source);
    }
}

test "SIMD integer reductions preserve lane width and signedness" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_integer_reductions.cy", @embedFile("vector_integer_reductions.cy"), 0);
}

test "SIMD checked integer reduction traps on intermediate and final overflow" {
    for ([_][]const u8{
        "[4]i8 = [127, 1, -1, 0]",
        "[4]i8 = [0, 0, -128, -1]",
        "[4]u8 = [64, 64, 64, 64]",
        "[2]u64 = [18446744073709551615, 1]",
    }) |input| {
        const source = try std.fmt.allocPrint(std.testing.allocator,
            \\import std.simd;
            \\fn main(): i32 {{
            \\    const data: {s};
            \\    const total = simd.reduce_add(simd.from_array(data));
            \\    return 0;
            \\}}
        , .{input});
        defer std.testing.allocator.free(source);
        try helpers.expectNativeFailure(std.testing.allocator, "reduce_overflow.cy", source);
    }
}

test "SIMD bitwise and wrapping reductions require integer vectors" {
    for ([_][]const u8{
        "simd.reduce_add_wrapping(values)",
        "simd.reduce_and(values)",
        "simd.reduce_or(values == values)",
        "simd.reduce_xor(values)",
    }) |expression| {
        const source = try std.fmt.allocPrint(std.testing.allocator, "import std.simd; fn main(): i32 {{ const values: vector<f32, 4> = simd.splat(1.0); const invalid = {s}; return 0; }}", .{expression});
        defer std.testing.allocator.free(source);
        try helpers.expectLoadedSemanticFailedMessage(std.testing.allocator, "integer_reduce_bad.cy", source, "requires fixed-width integer lanes");
    }
}

test "SIMD integer arithmetic, comparisons and bitwise operations preserve lane semantics" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_integers.cy", @embedFile("vector_integers.cy"), 0);
}

test "SIMD signed overflow traps on a single exceptional lane" {
    for ([_][]const u8{ "left / right", "left % right", "-left", "left + right", "left * right", "left >> right" }) |expression| {
        const source = try std.fmt.allocPrint(std.testing.allocator,
            \\import std.simd;
            \\fn main(): i32 {{
            \\    var left = simd.splat<i16, 4>(1);
            \\    var right = simd.splat<i16, 4>(1);
            \\    left[2] = -32768;
            \\    right[2] = -1;
            \\    const invalid = {s};
            \\    return 0;
            \\}}
        , .{expression});
        defer std.testing.allocator.free(source);
        try helpers.expectNativeFailure(std.testing.allocator, "signed_trap.cy", source);
    }
}

test "SIMD integer traps include failures outside the first lane" {
    for ([_][]const u8{
        "left + right",
        "left * right",
        "right - left",
        "left / zero",
        "left % zero",
        "left << right",
        "left >> right",
    }) |expression| {
        const source = try std.fmt.allocPrint(std.testing.allocator,
            \\import std.simd;
            \\fn main(): i32 {{
            \\    var left = simd.splat<u16, 4>(1);
            \\    var right = simd.splat<u16, 4>(1);
            \\    var zero = simd.splat<u16, 4>(1);
            \\    left[3] = 65535;
            \\    right[3] = 16;
            \\    zero[3] = 0;
            \\    const invalid = {s};
            \\    return 0;
            \\}}
        , .{expression});
        defer std.testing.allocator.free(source);
        try helpers.expectNativeFailure(std.testing.allocator, "integer_trap.cy", source);
    }
}

test "SIMD shuffles reorder, combine and repeat numeric and Boolean lanes" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_shuffles.cy", @embedFile("vector_shuffles.cy"), 0);
}

test "SIMD shuffles require constant in-range indices and matching inputs" {
    for ([_][]const u8{
        "simd.permute(values, [0, 1, 2, 4])",
        "simd.shuffle(values, values, [0, 1, 2, 8])",
        "simd.permute(values, [0, 1, 2, -1])",
        "simd.permute(values, [0, 1])",
        "simd.permute(values, [0, 1, 2, index])",
        "simd.permute(values, indices)",
        "simd.shuffle(values, simd.splat<f32, 2>(1.0), [0, 1, 2, 3])",
        "simd.shuffle(values, simd.splat<f64, 4>(1.0), [0, 1, 2, 3])",
    }) |expression| {
        const source = try std.fmt.allocPrint(std.testing.allocator,
            \\import std.simd;
            \\fn main(): i32 {{
            \\    const values: vector<f32, 4> = simd.splat(1.0);
            \\    var index: usize = 0;
            \\    var indices: [4]usize = [0, 1, 2, 3];
            \\    const invalid = {s};
            \\    return 0;
            \\}}
        , .{expression});
        defer std.testing.allocator.free(source);
        try helpers.expectLoadedSemanticFailed(std.testing.allocator, "shuffle_bad.cy", source);
    }
}

test "SIMD reductions preserve mask truth, pairwise order, NaNs and signed zeros" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_reductions.cy", @embedFile("vector_reductions.cy"), 0);
}

test "SIMD reductions reject incompatible inputs" {
    for ([_][]const u8{
        "simd.any(values)",
        "simd.all(true)",
        "simd.reduce_add(values == values)",
        "simd.reduce_min(values < values)",
        "simd.reduce_max(values > values)",
    }) |expression| {
        const source = try std.fmt.allocPrint(std.testing.allocator, "import std.simd; fn main(): i32 {{ const values: vector<f32, 4> = simd.splat(1.0); const invalid = {s}; return 0; }}", .{expression});
        defer std.testing.allocator.free(source);
        try helpers.expectLoadedSemanticFailed(std.testing.allocator, "reduction_bad.cy", source);
    }
}

test "SIMD mask logic covers every pair of Boolean lanes" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_masks.cy", @embedFile("vector_masks.cy"), 0);
}

test "SIMD mask logic rejects mixed widths and scalar operators" {
    for ([_][]const u8{
        "fn bad(left: mask<2>, right: mask<4>): mask<2> { return left & right; }",
        "fn bad(value: mask<4>): mask<4> { return value | true; }",
        "fn bad(value: mask<4>): bool { return value and value; }",
        "fn bad(value: mask<4>): bool { return value or value; }",
        "fn bad(value: vector<f32, 4>): mask<4> { return not value; }",
    }) |source| try helpers.expectSemanticFailed(std.testing.allocator, "mask_bad.cy", source);
}

test "SIMD lane reads, writes and array conversions preserve values" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_lanes.cy", @embedFile("vector_lanes.cy"), 0);
}

test "SIMD lane access checks bounds, mutability and constant indices" {
    try helpers.expectSemanticFailedMessage(std.testing.allocator, "lane_negative.cy", "fn bad(value: vector<f32, 4>): f32 { return value[-1]; }", "out of bounds");
    try helpers.expectSemanticFailedMessage(std.testing.allocator, "lane_past_end.cy", "fn bad(value: mask<4>): bool { return value[4]; }", "out of bounds");
    try helpers.expectSemanticFailedMessage(std.testing.allocator, "lane_dynamic.cy", "fn bad(value: vector<f64, 2>, index: usize): f64 { return value[index]; }", "compile-time constant");
    try helpers.expectSemanticFailedMessage(std.testing.allocator, "lane_write.cy", "fn bad(value: vector<f64, 2>): void { var copy = value; copy[2] = 1.0; }", "out of bounds");
    try helpers.expectSemanticFailedMessage(std.testing.allocator, "lane_const.cy", "fn bad(value: vector<f32, 4>): void { const copy = value; copy[0] = 1.0; }", "cannot assign through const");
    try helpers.expectLoadedSemanticFailed(std.testing.allocator, "lane_array.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    const data: [3]f32 = [1.0, 2.0, 3.0];
        \\    const invalid = simd.from_array(data);
        \\    return 0;
        \\}
    );
}

test "SIMD supports explicit and inferred vector widths" {
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "vector_widths.cy", @embedFile("vector_widths.cy"), 0);
}

test "SIMD infers nested broadcast width from sibling vector arguments" {
    const source =
        \\import std.simd;
        \\fn main(): i32 {
        \\    const data: [8]f32 = [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0];
        \\    var output: [8]f32 = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
        \\    const values: vector<f32, 8> = simd.load(data[..], 0);
        \\    const limited = simd.min(values, simd.splat(3.5));
        \\    const scaled = simd.mul_add(limited, simd.splat(2.0), simd.splat(1.0));
        \\    simd.store(output[..], 0, scaled);
        \\    if output[0] != 1.0 or output[3] != 7.0 or output[4] != 8.0 or output[7] != 8.0 {
        \\        return 1;
        \\    }
        \\    const integers: vector<i32, 8> = simd.splat(7);
        \\    const capped = simd.min(integers, simd.splat(3));
        \\    if simd.reduce_max(capped) != 3 or simd.reduce_min(capped) != 3 {
        \\        return 2;
        \\    }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "nested_broadcast.cy", source, 0);
}

test "SIMD requires an explicit or expected vector width" {
    for ([_][]const u8{
        "import std.simd; fn main(): i32 { const value = simd.splat(1.0); return 0; }",
        "import std.simd; fn main(): i32 { const data: [4]f32 = [0.0, 0.0, 0.0, 0.0]; const value = simd.load(data[..], 0); return 0; }",
        "import std.simd; fn main(): i32 { const value = simd.tail_mask(1); return 0; }",
    }) |source| {
        try helpers.expectLoadedSemanticFailedMessage(std.testing.allocator, "missing_width.cy", source, "could not infer generic parameter `N`");
    }
}

test "SIMD rejects invalid widths, elements and scalar operands" {
    for ([_][]const u8{
        "fn bad(value: vector<f32, 3>): void {}",
        "fn bad(value: vector<bool, 1>): void {}",
        "fn bad(value: mask<3>): void {}",
        "fn bad(value: vector<f64, 16>): void {}",
        "fn bad(left: vector<f32, 8>, right: vector<f32, 4>): vector<f32, 8> { return left + right; }",
        "fn bad(value: vector<usize, 4>): void {}",
        "fn bad(value: vector<u64, 16>): void {}",
        "fn bad(left: vector<u32, 4>, right: vector<i32, 4>): vector<u32, 4> { return left + right; }",
        "fn bad(value: vector<f32, 4>): vector<f32, 4> { return value +% value; }",
        "fn bad(value: vector<f32, 4>): vector<f32, 4> { return value + 1.0; }",
        "fn bad(value: vector<f32, 4>): bool { return value == value; }",
    }) |source| try helpers.expectSemanticFailed(std.testing.allocator, "simd_bad.cy", source);
}

test "SIMD rejects conflicting inferred lane counts and unsupported elements" {
    try helpers.expectLoadedSemanticFailedMessage(std.testing.allocator, "simd_nested_width.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    const values: vector<f32, 8> = simd.splat(1.0);
        \\    const result = simd.min(values, simd.splat<f32, 4>(2.0));
        \\    return 0;
        \\}
    , "conflicting inferred values");
    try helpers.expectLoadedSemanticFailed(std.testing.allocator, "simd_uninferable_nested_width.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    const result = simd.min(simd.splat(1.0), simd.splat(2.0));
        \\    return 0;
        \\}
    );
    try helpers.expectLoadedSemanticFailedMessage(std.testing.allocator, "simd_mask.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    const pair = simd.splat<f32, 2>(1.0);
        \\    const wide = simd.splat<f32, 8>(1.0);
        \\    const result = simd.select(pair == pair, wide, wide);
        \\    return 0;
        \\}
    , "conflicting inferred values");
    try helpers.expectLoadedSemanticFailedMessage(std.testing.allocator, "simd_bool.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    const result = simd.splat<bool, 4>(true);
        \\    return 0;
        \\}
    , "require f32 or f64");
}

test "SIMD bounds checks reject partial loads and stores" {
    try helpers.expectNativeFailure(std.testing.allocator, "simd_wide_load.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    const data: [4]f64 = [1.0, 2.0, 3.0, 4.0];
        \\    const value: vector<f64, 8> = simd.load(data[..], 0);
        \\    return 0;
        \\}
    );
    try helpers.expectNativeFailure(std.testing.allocator, "simd_wide_store.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    var data: [8]f32 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0];
        \\    simd.store(data[..], 1, simd.splat<f32, 8>(1.0));
        \\    return 0;
        \\}
    );
    try helpers.expectNativeFailure(std.testing.allocator, "simd_short.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    const data: [2]f32 = [1.0, 2.0];
        \\    const value: vector<f32, 4> = simd.load(data[..], 0);
        \\    return 0;
        \\}
    );
    try helpers.expectNativeFailure(std.testing.allocator, "simd_past_end.cy",
        \\import std.simd;
        \\fn main(): i32 {
        \\    var data: [4]f32 = [1.0, 2.0, 3.0, 4.0];
        \\    simd.store(data[..], 1, simd.splat<f32, 4>(1.0));
        \\    return 0;
        \\}
    );
}

test "SIMD guarded full-vector loop updates complete blocks" {
    const source =
        \\import std.simd;
        \\fn scale(items: []f32): void {
        \\    const factor: vector<f32, 4> = simd.splat(2.0);
        \\    var index: usize = 0;
        \\    while items.len() - index >= 4 {
        \\        const values: vector<f32, 4> = simd.load(items, index);
        \\        simd.store(items, index, values * factor);
        \\        index = index +% 4;
        \\    }
        \\}
        \\fn main(): i32 {
        \\    var values: [9]f32 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0];
        \\    scale(values[..]);
        \\    if values[3] != 8.0 { return 1; }
        \\    if values[7] != 16.0 { return 2; }
        \\    if values[8] != 9.0 { return 3; }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "simd_guarded_loop.cy", source, 0);
}

test "SIMD addition guard updates complete blocks" {
    const source =
        \\import std.simd;
        \\fn scale(items: []f32): void {
        \\    const factor: vector<f32, 4> = simd.splat(2.0);
        \\    var index: usize = 0;
        \\    while index + 4 <= items.len() {
        \\        const values: vector<f32, 4> = simd.load(items, index);
        \\        simd.store(items, index, values * factor);
        \\        index = index +% 4;
        \\    }
        \\}
        \\fn main(): i32 {
        \\    var values: [9]f32 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0];
        \\    scale(values[..]);
        \\    if values[3] != 8.0 { return 1; }
        \\    if values[7] != 16.0 { return 2; }
        \\    if values[8] != 9.0 { return 3; }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "simd_addition_guard.cy", source, 0);
}

test "SIMD insufficient loop guard still traps" {
    const source =
        \\import std.simd;
        \\fn read(items: []f32): void {
        \\    var index: usize = 0;
        \\    while items.len() - index >= 3 {
        \\        const values: vector<f32, 4> = simd.load(items, index);
        \\        break;
        \\    }
        \\}
        \\fn main(): i32 {
        \\    var backing: [8]f32 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0];
        \\    read(backing[0..3]);
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeFailure(std.testing.allocator, "simd_short_loop_guard.cy", source);
}

test "SIMD changed index invalidates loop bounds proof" {
    const source =
        \\import std.simd;
        \\fn read(items: []f32): void {
        \\    var index: usize = 0;
        \\    while items.len() - index >= 4 {
        \\        index = index +% 4;
        \\        const values: vector<f32, 4> = simd.load(items, index);
        \\        break;
        \\    }
        \\}
        \\fn main(): i32 {
        \\    var backing: [8]f32 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0];
        \\    read(backing[0..4]);
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeFailure(std.testing.allocator, "simd_changed_loop_index.cy", source);
}
