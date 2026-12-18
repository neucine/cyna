fn main(): i32 {
    const left: [11]f32 = [-5.0, -4.0, -3.0, -2.0, -1.0, 0.0, 1.0, 2.0, 3.0, 4.0, 5.0];
    const right: [11]f32 = [2.0, 1.0, 2.0, 1.0, 2.0, 1.0, 2.0, 1.0, 2.0, 1.0, 2.0];
    var length: usize = 0;
    while length <= 11 {
        var output: [12]f32 = [99.0, 99.0, 99.0, 99.0, 99.0, 99.0, 99.0, 99.0, 99.0, 99.0, 99.0, 99.0];
        add(output[0..length], left[0..length], right[0..length]);
        scale(output[0..length], 2.0);
        clamp(output[0..length], -4.0, 8.0);
        var total: f32 = 0.0;
        var product: f32 = 0.0;
        var index: usize = 0;
        while index < length {
            var expected = (left[index] + right[index]) * 2.0;
            if expected < -4.0 {
                expected = -4.0;
            }
            if expected > 8.0 {
                expected = 8.0;
            }
            if output[index] != expected {
                return 1;
            }
            total = total + left[index];
            product = product + left[index] * right[index];
            index = index + 1;
        }
        if output[length] != 99.0 {
            return 2;
        }
        if sum(left[0..length]) != total {
            return 3;
        }
        if dot(left[0..length], right[0..length]) != product {
            return 4;
        }
        length = length + 1;
    }
    return 0;
}
