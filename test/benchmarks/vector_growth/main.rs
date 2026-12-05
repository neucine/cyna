fn main() {
    let mut values: Vec<u32> = Vec::new();
    let mut value: u32 = 1;
    for _ in 0..3_000_000 {
        value = value.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
        values.push(value);
    }
    let total: u64 = values.iter().map(|&item| u64::from(item)).sum();
    println!("{total}");
}
