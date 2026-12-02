import std.fs;
import { FsError } from std.fs;

fn run(): i32 ! FsError {
    const base = "__ROOT_PATH__";
    const first = $"{base}/first.txt";
    const second = $"{base}/second.txt";
    const third = $"{base}/third.txt";
    try fs.write_file(first, "first");
    try fs.rename(first, second);
    if try fs.exists(first) { return 1; }
    if try fs.read_file(second) != "first" { return 2; }

    try fs.write_file(third, "third");
    try fs.rename(second, third);
    if try fs.read_file(third) != "first" { return 3; }
    if try fs.exists(second) { return 4; }

    const old_dir = $"{base}/old-dir";
    const new_dir = $"{base}/new-dir";
    try fs.mkdir(old_dir);
    try fs.rename(old_dir, new_dir);
    if try fs.exists(old_dir) { return 5; }
    if not try fs.exists(new_dir) { return 6; }

    const occupied_dir = $"{base}/occupied-dir";
    try fs.mkdir(occupied_dir);
    var rejected = false;
    fs.rename(new_dir, occupied_dir) catch (code) {
        if code != FsError.already_exists { return 7; }
        rejected = true;
    };
    if not rejected { return 8; }
    if not try fs.exists(new_dir) { return 9; }

    const absent = $"{base}/absent.txt";
    var missing = false;
    fs.rename(absent, second) catch (code) {
        if code != FsError.not_found { return 10; }
        missing = true;
    };
    if not missing { return 11; }
    return 42;
}

fn main(): i32 {
    return run() catch (code) { return 99; };
}
