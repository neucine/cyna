use std::time::Instant;

fn step(value: u32) -> u32 {
    if value % 2 == 0 { value / 2 + 101 }
    else { value.wrapping_mul(3).wrapping_add(1) }
}
fn advance(seed: u32) -> u32 {
    let mut value = seed;
    for _ in 0..240_000_000 { value = step(value); }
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
