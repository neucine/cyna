import std.simd;

fn main(): i32 {
    const input: [4]f32 = [1.0, 2.0, 3.0, 4.0];
    const values = simd.from_array(input);
    const last: usize = 3;
    const reversed = simd.permute(values, [last, 1 + 1, 1, 0]);
    if reversed[0] != 4.0 or reversed[1] != 3.0 or reversed[2] != 2.0 or reversed[3] != 1.0 {
        return 1;
    }
    const mixed = simd.shuffle(values, reversed, [0, 4, 1, 7]);
    if mixed[0] != 1.0 or mixed[1] != 4.0 or mixed[2] != 2.0 or mixed[3] != 1.0 {
        return 2;
    }
    const mask = values > simd.splat(2.0);
    const swapped = simd.permute(mask, [2, 3, 0, 1]);
    if not simd.all(swapped ^ mask) {
        return 3;
    }
    const pair: [2]f64 = [1.5, 2.5];
    const repeated = simd.permute<f64, 2>(simd.from_array(pair), [1, 1]);
    if simd.reduce_add(repeated) != 5.0 {
        return 4;
    }
    const wide = simd.splat<f32, 16>(1.0);
    const combined = simd.shuffle(wide, wide + wide, [0, 1, 2, 3, 4, 5, 6, 7, 24, 25, 26, 27, 28, 29, 30, 31]);
    if simd.reduce_add(combined) != 24.0 {
        return 5;
    }
    return 0;
}
