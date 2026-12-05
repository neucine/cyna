use std::time::Instant;

use std::ffi::c_void;
unsafe extern "C" {
    fn bench_make(value: usize) -> *mut c_void;
    fn bench_take(raw: *mut c_void) -> usize;
    fn bench_outstanding() -> usize;
}
fn roundtrip(value: usize) -> usize {
    unsafe {
        let handle = bench_make(value);
        if handle.is_null() { 0 } else { bench_take(handle) }
    }
}
fn advance(seed: u32) -> u32 {
    let mut total = seed;
    for index in 0..8_000_000u32 {
        total = total.wrapping_add(roundtrip((index % 256) as usize) as u32);
    }
    total
}

fn main() {
    let seed_bytes = std::fs::read("build/feature-seed.bin").unwrap();
    assert_eq!(seed_bytes.len(), 4);
    let mut value = u32::from_le_bytes(seed_bytes.try_into().unwrap());

    assert_eq!(roundtrip(42), 42);
    assert_eq!(unsafe { bench_outstanding() }, 0);
    for _ in 0..3 {
        value = advance(value);
    }

    for _ in 0..20 {
        let start = Instant::now();
        value = advance(value);
        let elapsed = start.elapsed().as_nanos();
        assert_eq!(unsafe { bench_outstanding() }, 0);
        println!("{elapsed}");
    }
    println!("{value}");
}
