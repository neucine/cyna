use std::time::Instant;

fn relay(input: Vec<u32>) -> Vec<u32> { input }

fn advance(seed: u32) -> u32 {
    let mut original = Vec::new();
    for index in 0..128u32 { original.push(index.wrapping_add(seed)); }
    let mut total = seed;
    for index in 0..5_000_000u32 {
        let copied = original.clone();
        let moved = relay(copied);
        total = total.wrapping_add(moved[(index % 128) as usize]);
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
