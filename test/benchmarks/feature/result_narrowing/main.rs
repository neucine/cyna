use std::time::Instant;

fn step(value: u32) -> Result<u32, ()> {
    if value == 0 { return Err(()); }
    Ok(value.wrapping_mul(1_664_525).wrapping_add(1_013_904_223))
}

fn advance(seed: u32) -> u32 {
    let mut value = seed;
    for _ in 0..120_000_000 {
        value = match step(value) { Ok(next) => next, Err(()) => return 0 };
    }
    value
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
