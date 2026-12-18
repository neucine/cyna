import std.simd;

fn kernel(input: []const f32, output: []f32, scale: f32): void {
    const values: vector<f32, 4> = simd.load(input, 1);
    const factor: vector<f32, 4> = simd.splat(scale);
    const scaled = (values * factor + factor) / factor - factor;
    const keep: mask<4> = scaled > factor;
    simd.store(output, 1, simd.select(keep, scaled, values));
}

fn main(): i32 {
    const input: [5]f32 = [99.0, -3.0, 0.0, 2.0, 5.0];
    var output: [5]f32 = [42.0, 0.0, 0.0, 0.0, 0.0];
    const scale: f32 = 2.0;
    kernel(input[..], output[..], scale);
    if output[0] != 42.0 {
        return 1;
    }
    var index: usize = 1;
    while index < 5 {
        const value = input[index];
        const scaled = (value * scale + scale) / scale - scale;
        var expected = value;
        if scaled > scale {
            expected = scaled;
        }
        if output[index] != expected {
            return 2;
        }
        index = index + 1;
    }
    return 0;
}
