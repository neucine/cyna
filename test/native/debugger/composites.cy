enum Fault {
    bad;
}

enum Color: u8 {
    red = 0,
    green = 1,
    blue = 2,
}

struct Point {
    x: i32;
    y: i64;
}

packed struct Header {
    kind: u8;
    mode: u16;
}

union Value {
    amount: i32;
}

fn touch(): void {
    return;
}

fn parse(flag: bool): i32 ! Fault {
    if flag {
        return 36;
    }
    throw Fault.bad;
}

fn consume_bytes(bytes: [:]u8): void {
    return;
}

fn inspect(seed: i32): i32 {
    var point: Point = Point { x: seed, y: 41 };
    point.x = point.x + 1;
    const packed_header: Header = Header { kind: 7, mode: 513 };
    const color: Color = Color.green;
    const value: Value = .amount(9);
    var maybe: ?i32 = seed;
    const none_value: ?i32 = none;
    const text: string = "cyna";
    const fixed: [3]i32 = [1, 2, 3];
    const view: []const i32 = fixed[..];
    var dense: [:]i32 = [4, 5];
    var sparse: [;]i32 = [; 4]i32;
    sparse[1] = 6;
    var total: i32 = seed;
    total = total + 1;
    const borrow: &const i32 = &total;
    var deferred_owned: [:]u8 = [3, 4];
    if seed > 0 {
        defer consume_bytes(deferred_owned);
    }
    maybe = 9;
    const parsed = parse(true);
    const loaded = parsed catch (code) { yield 0; };
    var moved: [:]u8 = [1, 2];
    if seed > 0 {
        consume_bytes(moved);
    }
    maybe = none;
    if seed > 0 {
        maybe = 9;
    }
    return total + loaded;
}

fn main(): i32 {
    return inspect(5);
}
