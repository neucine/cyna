import std.simd;

fn twice<T, const N: usize>(value: vector<T, N>): vector<T, N> {
    return value + value;
}

fn read_pair(items: []const f32): vector<f32, 2> {
    return simd.load(items, 0);
}

fn main(): i32 {
    const data: [9]f64 = [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0];
    var output: [9]f64 = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    const wide: vector<f64, 8> = simd.load(data[..], 1);
    const pivot: vector<f64, 8> = simd.splat(4.0);
    const keep: mask<8> = wide > pivot;
    simd.store(output[..], 1, simd.select(keep, twice(wide), pivot));
    if output[0] != 0.0 or output[1] != 4.0 or output[5] != 10.0 or output[8] != 16.0 {
        return 1;
    }
    const pair = simd.load<f64, 2>(data[..], 7);
    simd.store(output[..], 0, pair * simd.splat(2.0));
    if output[0] != 14.0 or output[1] != 16.0 or output[2] != 4.0 {
        return 2;
    }
    var floats: [16]f32 = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    const full: vector<f32, 16> = simd.splat(3.0);
    simd.store(floats[..], 0, full);
    if floats[15] != 3.0 {
        return 3;
    }
    const small = read_pair(floats[0..2]);
    simd.store(floats[..], 1, twice(small));
    if floats[1] != 6.0 or floats[2] != 6.0 or floats[3] != 3.0 {
        return 4;
    }
    return 0;
}
