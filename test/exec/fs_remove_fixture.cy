import std.fs;
import { FsError } from std.fs;

fn run(): i32 ! FsError {
    const base = "__ROOT_PATH__";
    const file = $"{base}/remove-me.txt";
    fs.write(file, "payload")!;
    if not fs.exists(file)! {
        return 1;
    }
    fs.remove(file)!;
    if fs.exists(file)! {
        return 2;
    }

    var missing = false;
    fs.remove(file) catch (code) {
        if code != FsError.not_found {
            return 3;
        }
        missing = true;
    };
    if not missing {
        return 4;
    }

    const directory = $"{base}/remove-directory";
    fs.make_dir(directory)!;
    var directory_rejected = false;
    fs.remove(directory) catch (code) {
        const ignored = code;
        directory_rejected = true;
    };
    if not directory_rejected {
        return 5;
    }
    if not fs.exists(directory)! {
        return 6;
    }
    fs.remove_dir(directory)!;

    const link = $"{base}/link-entry";
    const link_target = $"{base}/link-target.txt";
    if fs.exists(link)! {
        fs.remove(link)!;
        if fs.exists(link)! {
            return 7;
        }
        if not fs.exists(link_target)! {
            return 8;
        }
    }
    return 42;
}

fn main(): i32 {
    return run() catch (code) {
        return 99;
    };
}
