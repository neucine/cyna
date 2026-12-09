import std.fs;
import std.time;

extern c("bench_make") fn bench_make(value: c_size_t): ?*c_void;
extern c("bench_take") fn bench_take(raw: *c_void): c_size_t;
extern c("bench_outstanding") fn bench_outstanding(): c_size_t;

// The returned raw handle is owned by the caller until bench_take consumes it.
fn roundtrip(value: usize): usize {
    const handle = bench_make(value as c_size_t);
    if handle is raw { return bench_take(raw) as usize; }
    return 0;
}

fn advance(seed: u32): u32 {
    var total = seed;
    var index: u32 = 0;
    while index < 8000000 {
        total = total +% (roundtrip((index % 256) as usize) as u32);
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

    if roundtrip(42) != 42 or bench_outstanding() != 0 { return 5; }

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
        if bench_outstanding() != 0 { return 6; }
        print_int(finish - start, true);
        print_newline();
        batch = batch + 1;
    }
    print_int(value as i64, false);
    print_newline();
    return 0;
}
