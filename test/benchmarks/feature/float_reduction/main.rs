use std::time::Instant;

fn advance(seed: u32) -> u32 {
    let mut total = seed as f64;
    for index in 0..240_000_000u32 {
        total += (index % 4) as f64 * 0.5;
    }
    ((total as u64) % 4_294_967_296) as u32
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
