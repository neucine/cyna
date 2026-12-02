import std.path;

fn check(input: string, expected: string, code: i32): i32 {
    const normalized = path.normalize(input);
    if normalized != expected {
        return code;
    }
    return 0;
}

fn run(): i32 {
    if check("", ".", 1) != 0 {
        return 1;
    }
    if check("a//b///", "a/b/", 2) != 0 {
        return 2;
    }
    if check("//server/share", "//server/share", 3) != 0 {
        return 3;
    }
    if check("///a", "/a", 4) != 0 {
        return 4;
    }
    if check("../../a", "../../a", 5) != 0 {
        return 5;
    }
    if check("/a/../../b", "/b", 6) != 0 {
        return 6;
    }
    if check("a/./b/../c", "a/c", 7) != 0 {
        return 7;
    }
    if check("Keep/Case", "Keep/Case", 8) != 0 {
        return 8;
    }
    if check(".", ".", 9) != 0 {
        return 9;
    }
    if check("..", "..", 10) != 0 {
        return 10;
    }
    if check("a/..", ".", 11) != 0 {
        return 11;
    }
    if check("../", "../", 12) != 0 {
        return 12;
    }
    if check("//a/..", "//", 13) != 0 {
        return 13;
    }
    if check("///", "/", 14) != 0 {
        return 14;
    }
    if check("a/../../b", "../b", 15) != 0 {
        return 15;
    }
    return 42;
}

fn main(): i32 {
    return run();
}
