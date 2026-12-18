import std.simd;

fn main(): i32 {
    const input: [4]f32 = [-9.0, 0.0, 4.0, 16.0];
    const values = simd.from_array(input);
    const roots = simd.sqrt(simd.abs(values));
    if roots[0] != 3.0 or roots[1] != 0.0 or roots[2] != 2.0 or roots[3] != 4.0 {
        return 1;
    }
    const clipped = simd.min(simd.max(values, simd.splat<f32, 4>(-1.0)), simd.splat<f32, 4>(5.0));
    if clipped[0] != -1.0 or clipped[1] != 0.0 or clipped[2] != 4.0 or clipped[3] != 5.0 {
        return 2;
    }
    const factor: vector<f32, 4> = simd.splat(4097.0);
    const offset: vector<f32, 4> = simd.splat(-16785408.0);
    const fused = simd.mul_add(factor, factor, offset);
    const separate = factor * factor + offset;
    if fused[0] != 1.0 or separate[0] != 0.0 {
        return 3;
    }
    const sign: u32 = 0x80000000;
    var special = simd.sqrt(values);
    special[1] = sign as~ f32;
    const low = simd.min(special, values);
    const high = simd.max(values, special);
    const magnitude = simd.abs(special);
    if low[0] == low[0] or high[0] == high[0] {
        return 4;
    }
    if (low[1] as~ u32) != sign or (high[1] as~ u32) != 0 or (magnitude[1] as~ u32) != 0 {
        return 5;
    }
    const doubles = simd.splat<f64, 8>(-25.0);
    const five = simd.sqrt(simd.abs(doubles));
    if not simd.all(simd.mul_add(five, five, doubles) == simd.splat<f64, 8>(0.0)) {
        return 6;
    }
    const ints: [4]i16 = [-7, 0, 3, -1];
    const signed = simd.from_array(ints);
    const positive = simd.abs(signed);
    if positive[0] != 7 or positive[1] != 0 or positive[2] != 3 or positive[3] != 1 {
        return 7;
    }
    if not simd.all(simd.min(signed, positive) == signed) or not simd.all(simd.max(signed, positive) == positive) {
        return 8;
    }
    const bytes = simd.splat<u8, 16>(255);
    const one = simd.splat<u8, 16>(1);
    if not simd.all(simd.abs(bytes) == bytes) or not simd.all(simd.max(bytes, one) == bytes) or not simd.all(simd.min(bytes, one) == one) {
        return 9;
    }
    return 0;
}
