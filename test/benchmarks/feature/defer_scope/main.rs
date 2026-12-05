use std::time::Instant;

struct Record<'a> { total: &'a mut u32, value: u32 }
impl Drop for Record<'_> {
    fn drop(&mut self) { *self.total = self.total.wrapping_add(self.value); }
}

fn step(value: u32, total: &mut u32) -> u32 {
    let _record = Record { total, value: value % 4 };
    value.wrapping_mul(1_664_525).wrapping_add(1_013_904_223)
}

fn advance(seed: u32) -> u32 {
    let mut value = seed;
    let mut total = seed;
    for _ in 0..120_000_000 { value = step(value, &mut total); }
    total.wrapping_add(value)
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
