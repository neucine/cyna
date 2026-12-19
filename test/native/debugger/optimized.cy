extern c("cyna_opt_seed") fn cyna_opt_seed(): c_int;
extern c("cyna_opt_observe") fn cyna_opt_observe(value: c_int): c_int;

struct Point {
    x: i32;
    y: i64;
}

fn consume(bytes: [:]u8): void {
    return;
}

fn accumulate(seed: i32, depth: i32): i32 {
    var total: i32 = seed;
    if depth > 0 {
        total = total + depth;
        const child = accumulate(total, depth - 1);
        total = child + depth;
    }
    return total;
}

fn inspect(seed: i32): i32 {
    var point = Point { x: seed, y: 7 };
    point.x = point.x + 1;
    var owned: [:]u8 = [1, 2, 3];
    consume(owned);
    const observed: i32 = cyna_opt_observe((point.x + point.y as i32) as c_int) as i32;
    return observed;
}

fn main(): i32 {
    const result = accumulate(cyna_opt_seed() as i32, 3);
    return inspect(result);
}
