use std::time::Instant;

fn mix<T: Copy + std::ops::Mul<Output=T> + std::ops::Add<Output=T>>(value: T, multiplier: T, increment: T) -> T {
    value * multiplier + increment
}

fn advance(seed: u32) -> u32 {
    let mut value = seed;
    for _ in 0..120_000_000 {
        value = mix::<u32>(value, 1_664_525, 1_013_904_223);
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
