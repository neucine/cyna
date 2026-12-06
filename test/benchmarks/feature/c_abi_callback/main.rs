use std::time::Instant;

unsafe extern "C" { fn bench_apply(value: usize, callback: extern "C" fn(usize) -> usize) -> usize; }
extern "C" fn bench_callback(value: usize) -> usize { value + 1 }
fn apply(value: usize) -> usize { unsafe { bench_apply(value, bench_callback) } }
fn advance(seed: u32) -> u32 {
    let mut value = seed as usize;
    for _ in 0..120_000_000 { value = apply(value); }
    (value % 4_294_967_296) as u32
}

fn main() {
    let seed_bytes = std::fs::read("build/feature-seed.bin").unwrap();
    assert_eq!(seed_bytes.len(), 4);
    let mut value = u32::from_le_bytes(seed_bytes.try_into().unwrap());

    assert_eq!(apply(41), 42);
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
