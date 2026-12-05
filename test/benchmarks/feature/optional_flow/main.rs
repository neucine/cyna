use std::time::Instant;

fn classify(value: u32) -> Option<u8> {
    if value % 2 == 0 { Some((value % 256) as u8) } else { None }
}

fn advance(seed: u32) -> u32 {
    let mut value = seed;
    let mut total = seed;
    for _ in 0..120_000_000 {
        value = value.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
        match classify(value) {
            Some(item) => total = total.wrapping_add(item as u32),
            None => total = total.wrapping_add(1),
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
