use std::time::Instant;

unsafe extern "C" { fn bench_step(delta: usize) -> usize; }
fn process_id() -> usize { unsafe { bench_step(1) } }
fn advance(seed: u32) -> u32 {
    let mut value = seed;
    for _ in 0..180_000_000 {
        if process_id() > 0 { value = value.wrapping_add(1); }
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
