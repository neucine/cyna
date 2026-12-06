fn main() {
    let mut value: u32 = 1;
    for _ in 0..200_000_000 {
        value = value.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
    }
    println!("{value}");
}
