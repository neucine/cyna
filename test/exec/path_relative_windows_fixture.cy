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
    if try check("C:\\work", "C:/work/src/main.cy", "src\\main.cy", 1) != 0 {
        return 1;
    }
    if try check("c:\\work", "C:\\work\\x", "x", 2) != 0 {
        return 2;
    }
    if try check("C:work", "c:work\\src", "src", 3) != 0 {
        return 3;
    }
    if try check("\\work", "/work/src", "src", 4) != 0 {
        return 4;
    }
    if try check("\\\\server\\share\\work", "//server/share/work/src", "src", 5) != 0 {
        return 5;
    }
    if try check("C:\\work", "C:\\work\\src\\", "src\\", 6) != 0 {
        return 6;
    }
    if try check("C:\\Work", "C:\\work", "..\\work", 7) != 0 {
        return 7;
    }
    if try check("C:..\\x", "C:..\\y", "..\\y", 8) != 0 {
        return 8;
    }

    if try expect_error("C:\\work", "D:\\work", PathError.incompatible_roots, 9) != 0 {
        return 9;
    }
    if try expect_error("C:\\work", "C:work", PathError.incompatible_roots, 10) != 0 {
        return 10;
    }
    if try expect_error("\\work", "C:\\work", PathError.incompatible_roots, 11) != 0 {
        return 11;
    }
    if try expect_error(
        "\\\\server\\share\\work",
        "\\\\SERVER\\share\\work",
        PathError.incompatible_roots,
        12
    ) != 0 {
        return 12;
    }
    if try expect_error(
        "\\\\server\\Share\\work",
        "\\\\server\\share\\work",
        PathError.incompatible_roots,
        13
    ) != 0 {
        return 13;
    }
    if try expect_error("\\\\?\\C:\\work", "\\\\?\\C:\\work\\src", PathError.unsupported_path, 14) != 0 {
        return 14;
    }
    if try expect_error("C:..", "C:a", PathError.incompatible_roots, 15) != 0 {
        return 15;
    }
    return 42;
}

fn main(): i32 {
    return run() catch (code) {
        return 99;
    };
}
