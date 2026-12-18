import std.simd;

fn main(): i32 {
    const input: [4]f32 = [4.0, -2.0, 9.0, 1.0];
    const values = simd.from_array(input);
    const positive = values > simd.splat(0.0);
    if not simd.any(positive) or simd.all(positive) {
        return 1;
    }
    if simd.any(positive & (not positive)) or not simd.all(positive | (not positive)) {
        return 2;
    }
    if simd.reduce_add(values) != 12.0 or simd.reduce_min(values) != -2.0 or simd.reduce_max(values) != 9.0 {
        return 3;
    }
    const rounding: [4]f32 = [33554432.0, 1.0, -33554432.0, 1.0];
    if simd.reduce_add(simd.from_array(rounding)) != 0.0 {
        return 4;
    }
    var wide = simd.splat<f64, 8>(2.0);
    wide[6] = -4.0;
    wide[7] = 5.0;
    if simd.reduce_add(wide) != 13.0 or simd.reduce_min(wide) != -4.0 or simd.reduce_max(wide) != 5.0 {
        return 5;
    }
    const bits: u32 = 0x7fc00000;
    var pair = simd.splat<f32, 2>(0.0);
    pair[1] = bits as~ f32;
    const low = simd.reduce_min(pair);
    const high = simd.reduce_max(pair);
    if low == low or high == high {
        return 6;
    }
    const sign: u32 = 0x80000000;
    pair[1] = sign as~ f32;
    if (simd.reduce_min(pair) as~ u32) != sign or (simd.reduce_max(pair) as~ u32) != 0 {
        return 7;
    }
    const full = simd.splat<f32, 16>(1.0);
    if simd.reduce_add(full) != 16.0 or not simd.all(full == full) {
        return 8;
    }
    return 0;
}
