use std::time::Instant;

fn make_values(seed: u32) -> [u32; 1024] {
    let mut values = [0u32; 1024];
    for (i, value) in values.iter_mut().enumerate() {
        *value = (i as u32).wrapping_mul(1_664_525).wrapping_add(seed);
    }
    values
}

fn advance(values: &[u32], seed: u32) -> u32 {
    let mut total = seed;
    for index in 0..1_200_000_000u32 {
        total = total.wrapping_add(values[(index % 1024) as usize]);
    }
    total
}

fn main() {
    let bytes = std::fs::read("build/feature-seed.bin").unwrap();
    let mut value = u32::from_le_bytes(bytes.try_into().unwrap());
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
