import std.path;

fn check(input: string, expected: string, code: i32): i32 {
    const normalized = path.normalize(input);
    if normalized != expected {
        return code;
    }
    return 0;
}

fn run(): i32 {
    if check("a//b///", "a\\b\\", 1) != 0 {
        return 1;
    }
    if check("C:folder", "C:folder", 2) != 0 {
        return 2;
    }
    if check("C:folder\\..\\next", "C:next", 3) != 0 {
        return 3;
    }
    if check("C:\\a\\..\\b", "C:\\b", 4) != 0 {
        return 4;
    }
    if check("C:\\..\\a", "C:\\a", 5) != 0 {
        return 5;
    }
    if check("\\\\server\\share\\a\\..\\b", "\\\\server\\share\\b", 6) != 0 {
        return 6;
    }
    if check("\\\\server/share/a/../../b", "\\\\server\\share\\b", 7) != 0 {
        return 7;
    }
    if check("\\\\?\\C:\\a\\..\\b", "\\\\?\\C:\\a\\..\\b", 8) != 0 {
        return 8;
    }
    if check("\\\\.\\C:\\a\\..\\b", "\\\\.\\C:\\a\\..\\b", 9) != 0 {
        return 9;
    }
    if check("\\\\server\\share\\..\\x", "\\\\server\\share\\x", 10) != 0 {
        return 10;
    }
    if check("..\\..\\a", "..\\..\\a", 11) != 0 {
        return 11;
    }
    if check("a\\..\\..\\b", "..\\b", 12) != 0 {
        return 12;
    }
    if check("/a/../../b", "\\b", 13) != 0 {
        return 13;
    }
    return 42;
}

fn main(): i32 {
    return run();
}
