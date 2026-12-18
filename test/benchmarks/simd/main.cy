import std.simd;

fn scalar_scale(items: []f32): void {
    var index: usize = 0;
    while index < items.len() {
        items[index] = items[index] * 0.99999;
        index = index +% 1;
    }
}

fn vector_scale(items: []f32): void {
    const factor: vector<f32, 4> = simd.splat(0.99999);
    var index: usize = 0;
    while items.len() - index >= 4 {
        const value: vector<f32, 4> = simd.load(items, index);
        simd.store(items, index, value * factor);
        index = index +% 4;
    }
    const mask: mask<4> = simd.tail_mask(items.len() - index);
    const tail = simd.masked_load(items, index, mask, simd.splat<f32, 4>(0.0));
    simd.masked_store(items, index, mask, tail * factor);
}

fn scalar_poly(items: []f32): void {
    const coefficient: f32 = 0.125;
    const quarter: f32 = 0.25;
    const half: f32 = 0.5;
    var index: usize = 0;
    while index < items.len() {
        const value = items[index];
        items[index] = ((coefficient * value - quarter) * value + half) * value + coefficient;
        index = index +% 1;
    }
}

fn vector_poly(items: []f32): void {
    const coefficient: f32 = 0.125;
    const quarter: f32 = 0.25;
    const half: f32 = 0.5;
    const bias: vector<f32, 4> = simd.splat(coefficient);
    const quarter_vector: vector<f32, 4> = simd.splat(quarter);
    const half_vector: vector<f32, 4> = simd.splat(half);
    var index: usize = 0;
    while items.len() - index >= 4 {
        const value: vector<f32, 4> = simd.load(items, index);
        simd.store(items, index, ((bias * value - quarter_vector) * value + half_vector) * value + bias);
        index = index +% 4;
    }
    const mask: mask<4> = simd.tail_mask(items.len() - index);
    const tail = simd.masked_load(items, index, mask, simd.splat<f32, 4>(0.0));
    simd.masked_store(items, index, mask, ((bias * tail - quarter_vector) * tail + half_vector) * tail + bias);
}

fn scalar_wrap(items: []u32): void {
    var index: usize = 0;
    while index < items.len() {
        items[index] = items[index] *% 1664525 +% 1013904223;
        index = index +% 1;
    }
}

fn vector_wrap(items: []u32): void {
    const multiplier = simd.splat<u32, 4>(1664525);
    const increment = simd.splat<u32, 4>(1013904223);
    var index: usize = 0;
    while items.len() - index >= 4 {
        const value: vector<u32, 4> = simd.load(items, index);
        simd.store(items, index, value *% multiplier +% increment);
        index = index +% 4;
    }
    const mask: mask<4> = simd.tail_mask(items.len() - index);
    const tail = simd.masked_load(items, index, mask, simd.splat<u32, 4>(0));
    simd.masked_store(items, index, mask, tail *% multiplier +% increment);
}

fn main(): i32 {
    var data: [5]f32 = [];
    scalar_scale(data[..]);
    vector_scale(data[..]);
    scalar_poly(data[..]);
    vector_poly(data[..]);
    var words: [5]u32 = [];
    scalar_wrap(words[..]);
    vector_wrap(words[..]);
    return 0;
}
