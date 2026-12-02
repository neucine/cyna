import std.fs;
import { FsError } from std.fs;

fn run(): i32 ! FsError {
    const base = "__ROOT_PATH__";
    const source_link = $"{base}/source-link";
    const moved_link = $"{base}/moved-link";
    const target = $"{base}/target.txt";
    try fs.rename(source_link, moved_link);
    if not try fs.exists(target) { return 1; }
    if try fs.read_file(moved_link) != "target" { return 2; }

    const replacement = $"{base}/replacement.txt";
    const destination_link = $"{base}/destination-link";
    const other_target = $"{base}/other-target.txt";
    try fs.rename(replacement, destination_link);
    if try fs.read_file(destination_link) != "replacement" { return 3; }
    if try fs.read_file(other_target) != "other" { return 4; }
    return 42;
}

fn main(): i32 {
    return run() catch (code) { return 99; };
}
