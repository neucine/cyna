fn main(): i32 {
    var source: [:]u32 = [11, 17, 29];
    var copied = source.clone();
    copied[1] = 41;
    print_int((source[1] * 100 + copied[1]) as i64, false);
    print_newline();
    return 0;
}
