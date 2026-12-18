import std.simd;

fn main(): i32 {
    const data: [4]i8 = [-128, -1, 0, 127];
    const bytes = simd.from_array(data);
    const wide = bytes as vector<i32, 4>;
    const narrow = wide as vector<i8, 4>;
    if wide[0] != -128 or wide[3] != 127 or not simd.all(narrow == bytes) {
        return 1;
    }
    const negative = bytes as? vector<u16, 4>;
    if not (negative is none) {
        return 2;
    }
    const unsigned = simd.splat<u8, 4>(255);
    const expanded = unsigned as? vector<i16, 4>;
    if expanded is payload {
        if payload[2] != 255 {
            return 3;
        }
    } else {
        return 4;
    }
    const changed = unsigned as? vector<i8, 4>;
    if not (changed is none) {
        return 5;
    }
    const floats = wide as vector<f32, 4>;
    const doubles = floats as vector<f64, 4>;
    const small = doubles as vector<f32, 4>;
    if not simd.all(small == floats) or doubles[0] != -128.0 {
        return 6;
    }
    const fractions: [4]f64 = [-2.75, 3.5, 0.0, 127.9];
    const truncated = simd.from_array(fractions) as vector<i8, 4>;
    if truncated[0] != -2 or truncated[1] != 3 or truncated[3] != 127 {
        return 7;
    }
    var mixed = wide;
    mixed[3] = 128;
    const overflow = mixed as? vector<i8, 4>;
    if not (overflow is none) {
        return 8;
    }
    mixed[3] = 16777217;
    const rounded = mixed as? vector<f32, 4>;
    if not (rounded is none) {
        return 9;
    }
    const huge = simd.splat<u64, 2>(18446744073709551615);
    const inexact = huge as? vector<f64, 2>;
    if not (inexact is none) {
        return 10;
    }
    const limit = simd.splat<f64, 2>(18446744073709551616.0);
    const invalid = limit as? vector<u64, 2>;
    if not (invalid is none) {
        return 11;
    }
    const nan: vector<f32, 4> = simd.sqrt(simd.splat<f32, 4>(-1.0));
    const nan_int = nan as? vector<i32, 4>;
    const nan_float = nan as? vector<f64, 4>;
    if not (nan_int is none) or not (nan_float is none) {
        return 12;
    }
    const precise = simd.splat<f64, 2>(0.1);
    const lost = precise as? vector<f32, 2>;
    if not (lost is none) {
        return 13;
    }
    const positive = simd.splat<f32, 4>(255.5);
    const converted = positive as? vector<u8, 4>;
    if converted is integers {
        if integers[3] != 255 {
            return 14;
        }
    } else {
        return 15;
    }
    return 0;
}
