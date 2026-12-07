import std.fs;
import { CopyIfExists, FileKind, FsError } from std.fs;

fn expected_copy_error(
    from: string,
    to: string,
    policy: CopyIfExists,
    expected: FsError
): i32 ! FsError {
    const ignored = fs.copy(from, to, if_exists = policy) catch (code) {
        if code != expected {
            return 1;
        }
        return 0;
    };
    return 2;
}

fn run(): i32 ! FsError {
    const base = "__ROOT_PATH__";
    const source = $"{base}/copy-source.txt";
    const destination = $"{base}/copy-destination.txt";
    try fs.write_file(source, "copy-data");

    const copied = try fs.copy(source, destination);
    if copied != 9 {
        return 1;
    }
    if try fs.read<string>(destination) != "copy-data" {
        return 2;
    }

    if try expected_copy_error(source, destination, CopyIfExists.error, FsError.already_exists) != 0 {
        return 4;
    }
    if try fs.read_file(destination) != "copy-data" {
        return 5;
    }

    const directory = $"{base}/copy-directory";
    try fs.make_dir(directory);
    if try expected_copy_error(source, directory, CopyIfExists.error, FsError.is_directory) != 0 {
        return 7;
    }
    if try expected_copy_error(
        directory,
        $"{base}/copy-from-directory",
        CopyIfExists.error,
        FsError.is_directory
    ) != 0 {
        return 9;
    }

    const mode = try fs.unix_mode_from_bits(0o640);
    try fs.set_permissions(source, .unix(mode));
    try fs.write(destination, "old destination");
    const replaced = try fs.copy(source, destination, if_exists = CopyIfExists.replace);
    if replaced != 9 {
        return 10;
    }
    if try fs.read_file(destination) != "copy-data" {
        return 11;
    }
    const destination_info = try fs.metadata(destination);
    switch destination_info.permissions {
        .unix(destination_mode) => {
            if (fs.unix_mode_bits(destination_mode) & 0o777) != 0o640 {
                return 12;
            }
        }
        .windows(readonly) => {
            const ignored = readonly;
        }
    }

    if __HAS_SYMLINKS__ {
        const source_link = $"{base}/copy-source-link";
        const from_link = $"{base}/copy-from-link.txt";
        if try fs.copy(source_link, from_link) != 11 {
            return 13;
        }
        if try fs.read_file(from_link) != "link source" {
            return 14;
        }

        const destination_link = $"{base}/copy-destination-link";
        if try expected_copy_error(
            source,
            destination_link,
            CopyIfExists.error,
            FsError.already_exists
        ) != 0 {
            return 16;
        }

        const link_target = $"{base}/copy-destination-target.txt";
        if try fs.read_file(link_target) != "keep target" {
            return 17;
        }
        if try fs.copy(source, destination_link, if_exists = CopyIfExists.replace) != 9 {
            return 18;
        }
        const replaced_link = try fs.metadata(destination_link, follow_symlinks = false);
        if replaced_link.kind != FileKind.file {
            return 19;
        }
        if try fs.read_file(link_target) != "keep target" {
            return 20;
        }
    }
    return 42;
}

fn main(): i32 {
    return run() catch (code) {
        return 99;
    };
}
