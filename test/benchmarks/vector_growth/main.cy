fn main(): i32 {
    var values: List<u32> = list<u32>();
    var value: u32 = 1;
    var i: usize = 0;
    while i < 3000000 {
        value = value *% 1664525 +% 1013904223;
        values.push(value);
        i = i + 1;
    }
    var total: u64 = 0;
    for item in values[..] {
        total = total + item as u64;
    }
    print_int(total as i64, false);
    print_newline();
    return 0;
}
