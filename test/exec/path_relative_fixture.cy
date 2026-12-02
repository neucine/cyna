import std.path;
import { PathError } from std.path;

fn check(base: string, target: string, expected: string, code: i32): i32 ! PathError {
    if try path.relative(base, target) != expected {
        return code;
    }
    return 0;
}

fn expect_error(base: string, target: string, expected: PathError, code: i32): i32 ! PathError {
    const ignored = path.relative(base, target) catch (actual) {
        if actual != expected {
            return code;
        }
        return 0;
    };
    return code;
}

fn run(): i32 ! PathError {
    if try check("/work", "/work/src/main.cy", "src/main.cy", 1) != 0 {
        return 1;
    }
    if try check("/work/", "/work/src/main.cy", "src/main.cy", 2) != 0 {
        return 2;
    }
    if try check("/work", "/work/src/", "src/", 3) != 0 {
        return 3;
    }
    if try check("/work", "/work/", ".", 4) != 0 {
        return 4;
    }
    if try check("/work/src", "/work", "..", 5) != 0 {
        return 5;
    }
    if try check("/work/src", "/work/test", "../test", 6) != 0 {
        return 6;
    }
    if try check("/", "/a/b", "a/b", 7) != 0 {
        return 7;
    }
    if try check("/a/b", "/", "../../", 8) != 0 {
        return 8;
    }
    if try check("//server", "//server/x", "x", 9) != 0 {
        return 9;
    }
    if try check("a/b", "a/c", "../c", 10) != 0 {
        return 10;
    }
    if try check("../x", "../y", "../y", 11) != 0 {
        return 11;
    }
    if try check("a", "..", "../..", 12) != 0 {
        return 12;
    }
    if try check(".", "a", "a", 13) != 0 {
        return 13;
    }
    if try check("a", ".", "..", 14) != 0 {
        return 14;
    }
    if try check("a/b", "a/b/", ".", 15) != 0 {
        return 15;
    }

    if try expect_error("work", "/work", PathError.incompatible_roots, 16) != 0 {
        return 16;
    }
    if try expect_error("//server", "/server", PathError.incompatible_roots, 17) != 0 {
        return 17;
    }
    if try expect_error("../x", "x", PathError.incompatible_roots, 18) != 0 {
        return 18;
    }
    if try expect_error("..", "a", PathError.incompatible_roots, 19) != 0 {
        return 19;
    }
    return 42;
}

fn main(): i32 {
    return run() catch (code) {
        return 99;
    };
}
