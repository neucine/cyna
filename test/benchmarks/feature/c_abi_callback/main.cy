import std.fs;
import std.time;

extern c("bench_apply") fn bench_apply(value: c_size_t, callback: c fn(c_size_t): c_size_t): c_size_t;

export c("bench_callback") fn bench_callback(value: c_size_t): c_size_t {
    return value + 1;
}

fn apply(value: usize): usize {
    return bench_apply(value as c_size_t, bench_callback) as usize;
}

fn advance(seed: u32): u32 {
    var value: usize = seed as usize;
    var index: u32 = 0;
    while index < 120000000 {
        value = apply(value);
        index = index + 1;
    }
    return (value % 4294967296) as u32;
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

    if apply(41) != 42 { return 5; }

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
