use std::time::Instant;

fn advance(seed: u32) -> u32 {
    let original = String::from("abcdefghijklmnopqrstuvwxyz012345");
    let mut total = seed;
    for index in 0..6_000_000u32 {
        let copied = original.clone();
        total = total.wrapping_add(copied.as_bytes()[(index % 32) as usize] as u32);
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
