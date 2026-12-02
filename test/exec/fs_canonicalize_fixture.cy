import std.fs;
import { FsError } from std.fs;

fn expect_error(path: string, expected: FsError, code: i32): i32 ! FsError {
    const ignored = fs.canonicalize(path) catch (actual) {
        if actual != expected {
            return code;
        }
        return 0;
    };
    return code;
}

fn run(): i32 ! FsError {
    const base = "__ROOT_PATH__";
    const file = "__FILE_PATH__";
    const directory = "__DIRECTORY_PATH__";
    const noisy = $"{base}/./canonical-dir/../canonical.txt";

    if try fs.canonicalize(noisy) != file {
        return 1;
    }
    if try fs.canonicalize(directory) != directory {
        return 2;
    }
    if try expect_error($"{base}/canonical-missing", FsError.not_found, 3) != 0 {
        return 3;
    }

    if __UNIX__ {
        if try expect_error($"{file}/child", FsError.not_directory, 4) != 0 {
            return 4;
        }
    }

    if __HAS_SYMLINKS__ {
        const link = $"{base}/canonical-link.txt";
        if try fs.canonicalize(link) != file {
            return 5;
        }
        const directory_link = $"{base}/canonical-directory-link";
        if try fs.canonicalize(directory_link) != directory {
            return 6;
        }
        if try expect_error($"{base}/canonical-dangling", FsError.not_found, 7) != 0 {
            return 7;
        }
        if try expect_error($"{base}/canonical-cycle-a", FsError.too_many_symlinks, 8) != 0 {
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
