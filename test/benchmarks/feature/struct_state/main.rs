use std::time::Instant;

struct State { x: u32, y: u32 }

fn step(input: State) -> State {
    State { x: input.x.wrapping_mul(1_664_525).wrapping_add(input.y),
            y: input.y.wrapping_add(17) }
}

fn advance(seed: u32) -> u32 {
    let mut state = State { x: seed, y: seed.wrapping_add(17) };
    for _ in 0..120_000_000 { state = step(state); }
    state.x.wrapping_add(state.y)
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
