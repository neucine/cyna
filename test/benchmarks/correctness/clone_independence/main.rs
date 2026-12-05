fn main() {
    let source = vec![11u32, 17, 29];
    let mut copied = source.clone();
    copied[1] = 41;
    println!("{}", source[1] * 100 + copied[1]);
}
