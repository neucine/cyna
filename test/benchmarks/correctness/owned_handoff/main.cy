fn relay(input: [:]u32): [:]u32 { return input; }
fn main(): i32 {
    var source: [:]u32 = [11, 17, 29];
    const moved = relay(source);
    print_int((moved[0] + moved[1] + moved[2]) as i64, false);
    print_newline();
    return 0;
}
