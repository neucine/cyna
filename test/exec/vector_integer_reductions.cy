import std.simd;

fn main(): i32 {
    const input: [4]i32 = [-9, 2, 3, 10];
    const values = simd.from_array(input);
    if simd.reduce_add(values) != 6 or simd.reduce_min(values) != -9 or simd.reduce_max(values) != 10 {
        return 1;
    }
    const bytes: [4]u8 = [0x81, 0x83, 0x85, 0x89];
    const bits = simd.from_array(bytes);
    if simd.reduce_and(bits) != 0x81 or simd.reduce_or(bits) != 0x8f or simd.reduce_xor(bits) != 0x0e {
        return 2;
    }
    if simd.reduce_add_wrapping(bits) != 18 {
        return 3;
    }
    const signed = simd.splat<i8, 2>(127);
    if simd.reduce_add_wrapping(signed) != -2 {
        return 4;
    }
    var wide = simd.splat<u64, 8>(1);
    wide[7] = 18446744073709551615;
    if simd.reduce_min(wide) != 1 or simd.reduce_max(wide) != 18446744073709551615 {
        return 5;
    }
    if simd.reduce_add_wrapping(wide) != 6 {
        return 6;
    }
    const full = simd.splat<u16, 16>(3);
    if simd.reduce_add(full) != 48 or simd.reduce_xor(full) != 0 {
        return 7;
    }
    const order: [4]i8 = [126, 1, 1, -1];
    if simd.reduce_add(simd.from_array(order)) != 127 {
        return 8;
    }
    return 0;
}
