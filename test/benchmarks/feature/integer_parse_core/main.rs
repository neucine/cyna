use std::time::Instant;

fn parse(data: &[u8]) -> u64 {
    let mut total = 0u64;
    let mut number = 0u64;
    for &byte in data {
        if byte == b'\n' {
            total += number;
            number = 0;
        } else {
            number = number * 10 + u64::from(byte - b'0');
        }
    }
    total
}

fn batch(data: &mut [u8]) -> u64 {
    let mut total = 0u64;
    for pass in 0..32u32 {
        data[0] = b'0' + (pass % 10) as u8;
        total += parse(data);
    }
    total
}

fn main() {
    let mut data = std::fs::read("build/integers.txt").unwrap();
    let mut result = 0u64;
    for _ in 0..3 { result = batch(&mut data); }
    for _ in 0..20 {
        let start = Instant::now();
        result = batch(&mut data);
        println!("{}", start.elapsed().as_nanos());
    }
    println!("{result}");
}
