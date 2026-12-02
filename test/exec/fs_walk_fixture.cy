import std.fs;
import { FileKind, FsError } from std.fs;

fn missing_error(path: string): i32 ! FsError {
    var walker = fs.walk(path) catch (actual) {
        if actual != FsError.not_found {
            return 20;
        }
        return 0;
    };
    const maybe_entry = try walker.next();
    if maybe_entry is entry {
        return 21;
    }
    return 22;
}

fn terminal_error(path: string): i32 ! FsError {
    var walker = try fs.walk(path);
    const root = try walker.next();
    if root is root_entry {
        if root_entry.path != path or root_entry.depth != 0 {
            return 23;
        }
    } else {
        return 24;
    }

    var failed = false;
    while true {
        const maybe_entry = walker.next() catch (actual) {
            if actual != FsError.permission_denied {
                return 25;
            }
            failed = true;
            break;
        };
        if maybe_entry is entry {
            if not entry.path.ends_with("locked") {
                return 26;
            }
        } else {
            break;
        }
    }

    if failed {
        const maybe_entry = try walker.next();
        if maybe_entry is entry {
            return 27;
        }
    }
    return 0;
}

fn run(): i32 ! FsError {
    const base = "__ROOT_PATH__";
    const tree = $"{base}/walk-tree";
    const file = $"{base}/walk-file.txt";

    var walker = try fs.walk(tree);
    const root = try walker.next();
    if root is root_entry {
        if root_entry.path != tree or root_entry.kind != FileKind.dir or root_entry.depth != 0 {
            return 1;
        }
    } else {
        return 2;
    }

    var saw_alpha = false;
    var saw_alpha_child = false;
    var saw_beta = false;
    var saw_link = false;
    while true {
        const maybe_entry = try walker.next();
        if maybe_entry is entry {
            if entry.path.ends_with("alpha") {
                if entry.kind != FileKind.dir or entry.depth != 1 {
                    return 3;
                }
                saw_alpha = true;
            } else if entry.path.ends_with("alpha.txt") {
                if entry.kind != FileKind.file or entry.depth != 2 or not saw_alpha {
                    return 4;
                }
                saw_alpha_child = true;
            } else if entry.path.ends_with("beta.txt") {
                if entry.kind != FileKind.file or entry.depth != 1 {
                    return 5;
                }
                saw_beta = true;
            } else if entry.path.ends_with("directory-link") {
                if entry.kind != FileKind.symlink or entry.depth != 1 {
                    return 6;
                }
                saw_link = true;
            } else if entry.path.ends_with("linked.txt") {
                return 7;
            } else {
                return 8;
            }
        } else {
            break;
        }
    }
    if not saw_alpha or not saw_alpha_child or not saw_beta {
        return 9;
    }
    if __HAS_SYMLINKS__ and not saw_link {
        return 10;
    }
    const after_walk = try walker.next();
    if after_walk is extra {
        return 11;
    }

    var file_walker = try fs.walk(file);
    const file_entry = try file_walker.next();
    if file_entry is entry {
        if entry.path != file or entry.kind != FileKind.file or entry.depth != 0 {
            return 12;
        }
    } else {
        return 13;
    }
    const after_file = try file_walker.next();
    if after_file is extra {
        return 14;
    }

    var iterations: usize = 0;
    while iterations < 2048 {
        var short_walker = try fs.walk(tree);
        const short_root = try short_walker.next();
        if short_root is root_entry {
            if root_entry.path != tree or root_entry.depth != 0 {
                return 15;
            }
        } else {
            return 16;
        }
        iterations = iterations + 1;
    }

    const missing_result = try missing_error($"{base}/does-not-exist/");
    if missing_result != 0 {
        return missing_result;
    }

    if __UNIX__ {
        const error_tree = $"{base}/walk-error-tree";
        const locked = $"{base}/walk-error-tree/locked";
        const no_access = try fs.unix_mode_from_bits(0);
        const accessible = try fs.unix_mode_from_bits(448);
        try fs.set_permissions(locked, .unix(no_access));
        const error_result = try terminal_error(error_tree);
        try fs.set_permissions(locked, .unix(accessible));
        if error_result != 0 {
            return error_result;
        }
    }

    return 42;
}

fn main(): i32 {
    return run() catch (code) {
        return 99;
    };
}
