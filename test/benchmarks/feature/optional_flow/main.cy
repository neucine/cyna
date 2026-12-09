import std.fs;
import std.time;

fn classify(value: u32): ?u8 {
    if value % 2 == 0 { return (value % 256) as u8; }
    return none;
}

fn advance(seed: u32): u32 {
    var value = seed;
    var total = seed;
    var index: u32 = 0;
    while index < 120000000 {
        value = value *% 1664525 +% 1013904223;
        const maybe = classify(value);
        if maybe is item {
            total = total +% (item as u32);
        } else {
            total = total +% 1;
        }
        index = index + 1;
    }
    return total;
}

fn main(): i32 {
    const seed_bytes = fs.read<[:]u8>("build/feature-seed.bin") catch (code) {
        return 1;
    };
    if seed_bytes.len() != 4 {
        return 2;
    }
    var value: u32 = seed_bytes[0] as u32 +
        (seed_bytes[1] as u32 * 256) +
        (seed_bytes[2] as u32 * 65536) +
        (seed_bytes[3] as u32 * 16777216);

    var warmup: u32 = 0;
    while warmup < 3 {
        value = advance(value);
        warmup = warmup + 1;
    }

    var batch: u32 = 0;
    while batch < 20 {
        const start = time.monotonic_ns() catch (code) {
            return 3;
        };
        value = advance(value);
        const finish = time.monotonic_ns() catch (code) {
            return 4;
        };
        print_int(finish - start, true);
        print_newline();
        batch = batch + 1;
    }
    print_int(value as i64, false);
    print_newline();
    return 0;
}
