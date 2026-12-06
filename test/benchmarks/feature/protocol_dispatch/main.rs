use std::time::Instant;

trait Stepper { fn next(self) -> Self; }
struct Word { value: u32 }
impl Stepper for Word {
    fn next(self) -> Self {
        Self { value: self.value.wrapping_mul(1_664_525).wrapping_add(1_013_904_223) }
    }
}
fn step<T: Stepper>(value: T) -> T { value.next() }
fn advance(seed: u32) -> u32 {
    let mut word = Word { value: seed };
    for _ in 0..120_000_000 { word = step(word); }
    word.value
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
