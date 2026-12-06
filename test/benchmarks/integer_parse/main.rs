fn main() {
    let data = std::fs::read("build/integers.txt").unwrap();
    let mut total: u64 = 0;
    let mut number: u64 = 0;
    for byte in data {
        if byte == b'\n' {
            total += number;
            number = 0;
        } else {
            number = number * 10 + u64::from(byte - b'0');
        }
    }
    println!("{total}");
}
