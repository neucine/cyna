import std.fs;
import std.time;

fn step(value: u32): u32 {
    if value % 2 == 0 {
        return value / 2 + 101;
    }
    return value *% 3 +% 1;
}
fn advance(seed: u32): u32 {
    var value = seed;
    var index: u32 = 0;
    while index < 240000000 {
        value = step(value);
        index = index + 1;
    }
    return value;
}

fn main(): i32 {
    const bytes = fs.read<[:]u8>("build/feature-seed.bin") catch (code) { return 1; };
    if bytes.len() != 4 { return 2; }
    var value: u32 = bytes[0] as u32 + (bytes[1] as u32 * 256) +
        (bytes[2] as u32 * 65536) + (bytes[3] as u32 * 16777216);
    var warmup: u32 = 0;
    while warmup < 3 { value = advance(value); warmup = warmup + 1; }
    var batch: u32 = 0;
    while batch < 20 {
        const start = time.monotonic_ns() catch (code) { return 3; };
        value = advance(value);
        const finish = time.monotonic_ns() catch (code) { return 4; };
        print_int(finish - start, true);
        print_newline();
        batch = batch + 1;
    }
    print_int(value as i64, false);
    print_newline();
    return 0;
}
