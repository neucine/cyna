import std.simd;

fn invert(value: mask<4>): mask<4> {
    return not value;
}

fn main(): i32 {
    const input: [4]f32 = [0.0, 1.0, 2.0, 3.0];
    const values = simd.from_array(input);
    const left: mask<4> = values >= simd.splat<f32, 4>(2.0);
    const right: mask<4> = (values == simd.splat<f32, 4>(1.0)) | (values == simd.splat<f32, 4>(3.0));
    const both = left & right;
    const either = left | right;
    const different = left ^ right;
    if both[0] or both[1] or both[2] or not both[3] {
        return 1;
    }
    if either[0] or not either[1] or not either[2] or not either[3] {
        return 2;
    }
    if different[0] or not different[1] or not different[2] or different[3] {
        return 3;
    }
    const same = invert(different);
    const result = simd.to_array(simd.select(same, values, simd.splat<f32, 4>(-1.0)));
    if result[0] != 0.0 or result[1] != -1.0 or result[2] != -1.0 or result[3] != 3.0 {
        return 4;
    }
    return 0;
}
