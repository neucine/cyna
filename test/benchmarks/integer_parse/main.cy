import std.fs;

fn main(): i32 {
    const data = fs.read<[:]u8>("build/integers.txt") catch (code) {
        return 1;
    };
    var total: u64 = 0;
    var number: u64 = 0;
    for byte in data[..] {
        if byte == 10 {
            total = total + number;
            number = 0;
        } else {
            number = number * 10 + (byte - 48) as u64;
        }
    }
    print_int(total as i64, false);
    print_newline();
    return 0;
}
