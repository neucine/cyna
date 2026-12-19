import std.simd;

fn inspect(seed: i32): i32 {
    const ints: [4]i32 = [seed, seed + 1, seed + 2, seed + 3];
    const lanes: vector<i32, 4> = simd.from_array(ints);
    const positive: mask<4> = lanes > simd.splat(0);
    const floats: vector<f32, 4> = simd.splat(1.5);
    const bytes: vector<u8, 16> = simd.splat(7);
    const tail: mask<16> = simd.tail_mask<16>(3);
    return seed;
}

fn main(): i32 {
    if inspect(5) != 5 {
        return 1;
    }
    return 42;
}
