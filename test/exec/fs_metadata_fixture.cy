import std.fs;
import { FileKind, FsError } from std.fs;

fn missing_metadata_status(path: string): i32 ! FsError {
    const ignored = fs.metadata(path) catch (code) {
        if code != FsError.not_found {
            return 1;
        }
        return 0;
    };
    return 2;
}

fn invalid_mode_status(): i32 ! FsError {
    const ignored = fs.unix_mode_from_bits(0o10000) catch (code) {
        if code != FsError.invalid_mode {
            return 1;
        }
        return 0;
    };
    return 2;
}

fn run(): i32 ! FsError {
    const base = "__ROOT_PATH__";
    const file = $"{base}/metadata-file.txt";
    try fs.write_file(file, "payload");

    const info = try fs.metadata(file);
    if info.kind != FileKind.file {
        return 1;
    }
    if info.size is size {
        if size != 7 {
            return 2;
        }
    } else {
        return 3;
    }
    if info.modified_ns is modified {
        const ignored = modified;
    } else {
        return 4;
    }
    switch info.permissions {
        .unix(mode) => {
            const bits = fs.unix_mode_bits(mode);
            if (bits & 0o600) != 0o600 {
                return 5;
            }
            const updated_mode = fs.unix_mode_from_bits(0o640) catch (code) {
                if code != FsError.invalid_mode {
                    return 6;
                }
                return 0;
            };
            try fs.set_permissions(file, .unix(updated_mode));
            const updated = try fs.metadata(file);
            switch updated.permissions {
                .unix(mode_after) => {
                    if (fs.unix_mode_bits(mode_after) & 0o777) != 0o640 {
                        return 7;
                    }
                }
                .windows(readonly_after) => {
                    const ignored = readonly_after;
                    return 8;
                }
            }
        }
        .windows(readonly) => {
            const ignored = readonly;
        }
    }

    var opened = try fs.open_read(file);
    const handle_info = try opened.metadata();
    if handle_info.kind != FileKind.file {
        return 9;
    }
    if handle_info.size is size {
        if size != 7 {
            return 10;
        }
    } else {
        return 11;
    }
    try opened.close();

    const directory = $"{base}/metadata-directory";
    try fs.mkdir(directory);
    const directory_info = try fs.metadata(directory);
    if directory_info.kind != FileKind.dir {
        return 12;
    }
    if directory_info.size is size {
        const ignored = size;
        return 13;
    }

    if __HAS_SYMLINKS__ {
        const link = $"{base}/metadata-link";
        const link_info = try fs.metadata(link);
        if link_info.kind != FileKind.file {
            return 14;
        }
        if link_info.size is size {
            if size != 9 {
                return 15;
            }
        } else {
            return 16;
        }

        const entry_info = try fs.metadata(link, follow_symlinks = false);
        if entry_info.kind != FileKind.symlink {
            return 17;
        }
        if entry_info.size is size {
            const ignored = size;
            return 18;
        }

        const dangling = $"{base}/metadata-dangling";
        if try missing_metadata_status(dangling) != 0 {
            return 19;
        }
        const dangling_info = try fs.metadata(dangling, follow_symlinks = false);
        if dangling_info.kind != FileKind.symlink {
            return 20;
        }
    }

    if try invalid_mode_status() != 0 {
        return 21;
    }
    return 42;
}

fn main(): i32 {
    return run() catch (code) {
        return 99;
    };
}
