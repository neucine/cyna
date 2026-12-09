import std.fs;
import std.time;

fn parse(data: []const u8): u64 {
    var total: u64 = 0;
    var number: u64 = 0;
    for byte in data {
        if byte == 10 {
            total = total + number;
            number = 0;
        } else {
            number = number * 10 + (byte - 48) as u64;
        }
    }
    return total;
}

fn batch(data: &[:]u8): u64 {
    var total: u64 = 0;
    var pass: u32 = 0;
    while pass < 32 {
        data[0] = (48 + pass % 10) as u8;
        total = total + parse(data[..]);
        pass = pass + 1;
    }
    return total;
}

fn main(): i32 {
    var data = fs.read<[:]u8>("build/integers.txt") catch (code) { return 1; };
    var result: u64 = 0;
    var warmup: u32 = 0;
    while warmup < 3 {
        result = batch(&data);
        warmup = warmup + 1;
    }
    var sample: u32 = 0;
    while sample < 20 {
        const start = time.monotonic_ns() catch (code) { return 2; };
        result = batch(&data);
        const finish = time.monotonic_ns() catch (code) { return 3; };
        print_int(finish - start, true);
        print_newline();
        sample = sample + 1;
    }
    print_int(result as i64, false);
    print_newline();
    return 0;
}
