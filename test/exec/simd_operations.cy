import std.simd;

fn scale(items: []f32, factor: f32): void {
    const factors: vector<f32, 4> = simd.splat(factor);
    var index: usize = 0;
    while items.len() - index >= 4 {
        const values: vector<f32, 4> = simd.load(items, index);
        simd.store(items, index, values * factors);
        index = index + 4;
    }
    while index < items.len() {
        items[index] = items[index] * factor;
        index = index + 1;
    }
}

fn add(output: []f32, left: []const f32, right: []const f32): void {
    if output.len() != left.len() or output.len() != right.len() {
        panic("numeric.add requires equal slice lengths");
    }
    var index: usize = 0;
    while output.len() - index >= 4 {
        const values: vector<f32, 4> = simd.load<f32, 4>(left, index) + simd.load<f32, 4>(right, index);
        simd.store(output, index, values);
        index = index + 4;
    }
    while index < output.len() {
        output[index] = left[index] + right[index];
        index = index + 1;
    }
}

fn clamp(items: []f32, lower: f32, upper: f32): void {
    if not (lower <= upper) {
        panic("numeric.clamp requires ordered bounds");
    }
    const low: vector<f32, 4> = simd.splat(lower);
    const high: vector<f32, 4> = simd.splat(upper);
    var index: usize = 0;
    while items.len() - index >= 4 {
        const values: vector<f32, 4> = simd.load(items, index);
        const bounded = simd.select(values < low, low, values);
        simd.store(items, index, simd.select(bounded > high, high, bounded));
        index = index + 4;
    }
    while index < items.len() {
        const value = items[index];
        if value < lower {
            items[index] = lower;
        } else if value > upper {
            items[index] = upper;
        }
        index = index + 1;
    }
}

fn fold_lanes(values: vector<f32, 4>): f32 {
    var lanes: [4]f32 = [0.0, 0.0, 0.0, 0.0];
    simd.store(lanes[..], 0, values);
    return (lanes[0] + lanes[1]) + (lanes[2] + lanes[3]);
}

fn sum(items: []const f32): f32 {
    var totals: vector<f32, 4> = simd.splat(0.0);
    var index: usize = 0;
    while items.len() - index >= 4 {
        totals = totals + simd.load<f32, 4>(items, index);
        index = index + 4;
    }
    var total = fold_lanes(totals);
    while index < items.len() {
        total = total + items[index];
        index = index + 1;
    }
    return total;
}

fn dot(left: []const f32, right: []const f32): f32 {
    if left.len() != right.len() {
        panic("numeric.dot requires equal slice lengths");
    }
    var totals: vector<f32, 4> = simd.splat(0.0);
    var index: usize = 0;
    while left.len() - index >= 4 {
        totals = totals + simd.load<f32, 4>(left, index) * simd.load<f32, 4>(right, index);
        index = index + 4;
    }
    var total = fold_lanes(totals);
    while index < left.len() {
        total = total + left[index] * right[index];
        index = index + 1;
    }
    return total;
}
