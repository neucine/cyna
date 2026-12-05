fn main(): i32 {
    var value: u32 = 1;
    var i: u32 = 0;
    while i < 200000000 {
        value = value *% 1664525 +% 1013904223;
        i = i + 1;
    }
    print_int(value as i64, false);
    print_newline();
    return 0;
}
