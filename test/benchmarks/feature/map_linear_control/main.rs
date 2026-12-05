use std::time::Instant;

fn make_values(seed: u32) -> Vec<(u32, u32)> {
    let mut values = Vec::new();
    for fill in 0..1024u32 {
        values.push((fill, fill.wrapping_mul(17).wrapping_add(seed)));
    }
    values
}

fn advance(view: &Vec<(u32, u32)>, seed: u32) -> u32 {
    let mut total = seed;
    for index in 0..800_000u32 {
        total = total.wrapping_add(view.iter().find(|(key, _)| *key == index % 1024).unwrap().1);
    }
    total
}

fn main() {
    let seed_bytes = std::fs::read("build/feature-seed.bin").unwrap();
    assert_eq!(seed_bytes.len(), 4);
    let mut value = u32::from_le_bytes(seed_bytes.try_into().unwrap());

    for _ in 0..3 {
        let values = make_values(value);
        value = advance(&values, value);
    }

    for _ in 0..20 {
        let values = make_values(value);
        let start = Instant::now();
        value = advance(&values, value);
        println!("{}", start.elapsed().as_nanos());
    }
    println!("{value}");
}
