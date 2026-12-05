fn main(): i32 {
    const small = (300 as u32) as? u8;
    if small is none {
        print_int(1, false);
        print_newline();
        return 0;
    }
    return 1;
}
