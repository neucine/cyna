import std.simd;

fn main(): i32 {
    const input: [8]f32 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0];
    var values = simd.from_array(input);
    const last = 7;
    values[last] = values[1 + 2] * 3.0;
    if values[7] != 12.0 or input[7] != 8.0 {
        return 1;
    }
    var mask = values > simd.splat(6.0);
    mask[0] = true;
    if not mask[0] or mask[5] or not mask[7] {
        return 2;
    }
    const output: [8]f32 = simd.to_array(values);
    values[0] = 99.0;
    var index: usize = 0;
    while index < 7 {
        if output[index] != input[index] {
            return 3;
        }
        index = index + 1;
    }
    if output[index] != 12.0 {
        return 4;
    }
    const pair: [2]f64 = [2.5, 3.5];
    var doubles = simd.from_array(pair);
    doubles[0] = doubles[1];
    const result = simd.to_array(doubles);
    if result[0] != 3.5 or result[1] != 3.5 {
        return 5;
    }
    return 0;
}
