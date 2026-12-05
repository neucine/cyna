fn main() {
    println!("{}", if u8::try_from(300u32).is_err() { 1 } else { 0 });
}
