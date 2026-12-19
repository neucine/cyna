enum Fault { bad; }

fn cleanup(): void {
    return;
}

fn check(fail: bool): void!Fault {
    if fail {
        throw Fault.bad;
    }
    return;
}

fn work(fail: bool): i32!Fault {
    defer cleanup();
    var count: i32 = 0;
    while count < 2 {
        count = count + 1;
    }
    const values: [2]i32 = [1, 2];
    for value in values {
        count = count + value;
    }
    check(fail)!;
    switch count {
        5 => {
            return 33;
        }
        _ => { return 0; }
    }
}

fn main(): i32 {
    const first = work(false) catch (code) { yield 0; };
    const second = work(true) catch (code) { yield 9; };
    return first + second;
}
