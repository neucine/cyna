use std::time::Instant;

fn advance(seed: u32) -> u32 {
    let mut value = seed % 1_000_003;
    for _ in 0..120_000_000 {
        value = value.checked_add(17).unwrap() % 1_000_003;
    }
    value
}

fn main() {
    let bytes = std::fs::read("build/feature-seed.bin").unwrap();
    let mut value = u32::from_le_bytes(bytes.try_into().unwrap());
    for _ in 0..3 { value = advance(value); }
    for _ in 0..20 {
        let start = Instant::now();
        value = advance(value);
        println!("{}", start.elapsed().as_nanos());
    }
    println!("{value}");
}
