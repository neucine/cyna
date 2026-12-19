fn compute(seed: i32, enabled: bool): i32 {
    const offset: i32 = 2;
    var total: i32 = seed;
    if enabled {
        const loaded: Value = .amount(7);
        switch loaded {
            .amount(offset) => {
                const delta: i32 = offset + 1;
                total = total + delta;
            }
        }
    }
    return total + offset;
}

fn main(): i32 {
    const result: i32 = compute(32, true);
    const owned: [:]u8 = [1, 2];
    consume(owned);
    const count: u32 = 23;
    const ratio: f64 = 1.5;
    return result;
}

fn consume(bytes: [:]u8): void {
    return;
}

union Value { amount: i32; }
