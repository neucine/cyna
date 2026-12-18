import std.simd;

fn main(): i32 {
    const input: [4]i32 = [-7, 0, 3, 9];
    const values = simd.from_array(input);
    const two: vector<i32, 4> = simd.splat(2);
    const adjusted = (values + two) * two - two;
    const result = simd.to_array(adjusted);
    var index: usize = 0;
    while index < 4 {
        if result[index] != (input[index] + 2) * 2 - 2 {
            return 1;
        }
        index = index + 1;
    }
    const quotient = values / two;
    const remainder = values % two;
    if quotient[0] != -3 or remainder[0] != -1 or quotient[3] != 4 {
        return 2;
    }
    const shifted = (values << two) >> two;
    if not simd.all(shifted == values) or not simd.any(values < simd.splat(0)) {
        return 3;
    }
    const negated = -values;
    if negated[0] != 7 or negated[3] != -9 {
        return 4;
    }
    var bytes: vector<u8, 16> = simd.splat(255);
    bytes[15] = 128;
    const one = simd.splat<u8, 16>(1);
    const wrapped = bytes +% one;
    const product = bytes *% bytes;
    if wrapped[0] != 0 or wrapped[15] != 129 or product[0] != 1 or product[15] != 0 {
        return 5;
    }
    if not simd.all((wrapped -% one) == bytes) or not simd.all(bytes > one) {
        return 6;
    }
    const bits = (~bytes & one) | (bytes ^ one);
    const half = bytes >> one;
    if bits[0] != 254 or bits[15] != 129 or half[15] != 64 {
        return 7;
    }
    const selected = simd.select(bytes >= simd.splat<u8, 16>(200), bytes, one);
    const output = simd.to_array(selected);
    if output[0] != 255 or output[15] != 1 {
        return 8;
    }
    const signed = simd.splat<i8, 2>(127) +% simd.splat<i8, 2>(1);
    if signed[0] != -128 {
        return 9;
    }
    const large = simd.splat<u64, 8>(18446744073709551615);
    const small = simd.splat<u64, 8>(1);
    if not simd.all(large > small) or not simd.all((large +% small) < small) {
        return 10;
    }
    const negative: vector<i64, 2> = simd.splat(-8);
    const divided = negative / simd.splat<i64, 2>(2);
    if divided[0] != -4 {
        return 11;
    }
    const high = simd.splat<u32, 4>(4294967295);
    if not simd.all(high > simd.splat<u32, 4>(1)) {
        return 12;
    }
    return 0;
}
