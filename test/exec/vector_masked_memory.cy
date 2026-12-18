import std.simd;

fn scale(items: []f32, factor: f32): void {
    const factors: vector<f32, 4> = simd.splat(factor);
    var index: usize = 0;
    while items.len() - index >= 4 {
        const values: vector<f32, 4> = simd.load(items, index);
        simd.store(items, index, values * factors);
        index = index + 4;
    }
    const mask: mask<4> = simd.tail_mask<4>(items.len() - index);
    const tail = simd.masked_load(items, index, mask, simd.splat<f32, 4>(0.0));
    simd.masked_store(items, index, mask, tail * factors);
}

fn main(): i32 {
    var data: [8]f32 = [-1.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, -2.0];
    scale(data[1..7], 2.0);
    scale(data[1..1], 3.0);
    scale(data[1..5], 1.0);
    if data[0] != -1.0 or data[7] != -2.0 {
        return 1;
    }
    const expected: [6]f32 = [2.0, 4.0, 6.0, 8.0, 10.0, 12.0];
    var index: usize = 0;
    while index < 6 {
        if data[index + 1] != expected[index] {
            return 2;
        }
        index = index + 1;
    }
    var mask: mask<4> = simd.tail_mask(3);
    mask[1] = false;
    const fallback: [4]i32 = [-1, -2, -3, -4];
    var ints: [4]i32 = [10, 20, 30, 40];
    const mixed = simd.masked_load(ints[..], 1, mask, simd.from_array(fallback));
    if mixed[0] != 20 or mixed[1] != -2 or mixed[2] != 40 or mixed[3] != -4 {
        return 3;
    }
    simd.masked_store(ints[..], 1, mask, mixed + simd.splat<i32, 4>(1));
    if ints[0] != 10 or ints[1] != 21 or ints[2] != 30 or ints[3] != 41 {
        return 4;
    }
    const full: mask<8> = simd.tail_mask(99);
    if not simd.all(full) or simd.any(simd.tail_mask<2>(0)) {
        return 5;
    }
    var bytes: [1]u8 = [42];
    const first = simd.tail_mask<16>(1);
    const wide = simd.masked_load<u8, 16>(bytes[..], 0, first, simd.splat<u8, 16>(7));
    if wide[0] != 42 or wide[15] != 7 {
        return 6;
    }
    simd.masked_store<u8, 16>(bytes[..], 0, first, simd.splat<u8, 16>(8));
    if bytes[0] != 8 {
        return 7;
    }
    const disabled = simd.tail_mask<4>(0);
    const defaults = simd.from_array(fallback);
    const untouched = simd.masked_load(ints[..], 4, disabled, defaults);
    if not simd.all(untouched == defaults) {
        return 8;
    }
    return 0;
}
