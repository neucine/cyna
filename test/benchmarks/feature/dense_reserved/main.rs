use std::time::Instant;

fn advance(seed: u32) -> u32 {
    let mut total = seed;
    for _ in 0..3250 {
        let mut values: Vec<u32> = Vec::with_capacity(100_000);
        for index in 0..100_000u32 {
            values.push(index.wrapping_add(total));
        }
        for item in &values {
            total = total.wrapping_add(*item);
        }
    }
    total
}

fn main() {
    let seed_bytes = std::fs::read("build/feature-seed.bin").unwrap();
    assert_eq!(seed_bytes.len(), 4);
    let mut value = u32::from_le_bytes(seed_bytes.try_into().unwrap());

    for _ in 0..3 {
        value = advance(value);
    }

    for _ in 0..20 {
        let start = Instant::now();
        value = advance(value);
        println!("{}", start.elapsed().as_nanos());
    }
    println!("{value}");
}
