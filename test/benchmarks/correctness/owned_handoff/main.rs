fn relay(input: Vec<u32>) -> Vec<u32> { input }
fn main() {
    let source = vec![11u32, 17, 29];
    let moved = relay(source);
    println!("{}", moved.iter().sum::<u32>());
}
