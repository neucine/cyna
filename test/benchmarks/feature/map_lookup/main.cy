import std.fs;
import std.time;

fn make_values(seed: u32): Map<u32, u32> {
    var values: Map<u32, u32> = map<u32, u32>();
    var fill: u32 = 0;
    while fill < 1024 {
        values[fill] = fill *% 17 +% seed;
        fill = fill + 1;
    }
    return values;
}

fn advance(view: &Map<u32, u32>, seed: u32): u32 {
    var total = seed;
    var index: u32 = 0;
    while index < 800000 {
        total = total +% view[index % 1024];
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
        var values = make_values(value);
        value = advance(&values, value);
        warmup = warmup + 1;
    }

    var batch: u32 = 0;
    while batch < 20 {
        var values = make_values(value);
        const start = time.monotonic_ns() catch (code) {
            return 3;
        };
        value = advance(&values, value);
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
