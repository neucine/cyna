//! Files, directories, metadata, and filesystem traversal.

import std.io;

pub enum FsError: i32 {
    not_found = 0,
    permission_denied,
    already_exists,
    invalid_path,
    io_error,
    invalid_mode,
    invalid_utf8,
    cross_device,
    unsupported,
    is_directory,
    not_regular_file,
    not_directory,
    too_many_symlinks,
}

pub enum FileKind: i32 {
    file = 0,
    dir,
    symlink,
    other,
}

pub flags UnixMode: u32 {
    owner_read = 256,
    owner_write = 128,
    owner_execute = 64,
    group_read = 32,
    group_write = 16,
    group_execute = 8,
    other_read = 4,
    other_write = 2,
    other_execute = 1,
    setuid = 2048,
    setgid = 1024,
    sticky = 512,
}

pub fn unix_mode_from_bits(bits: u32): UnixMode ! FsError {
    if (bits & 4095) != bits {
        throw FsError.invalid_mode;
    }
    return bits as UnixMode;
}

pub fn unix_mode_bits(mode: UnixMode): u32 {
    return mode as u32;
}

pub union Permissions {
    unix: UnixMode;
    windows: bool;
}

pub enum CopyIfExists {
    error;
    replace;
}

pub struct Metadata {
    pub kind: FileKind;
    pub size: ?u64;
    pub modified_ns: ?i64;
    pub permissions: Permissions;
}

pub flags OpenMode: u8 {
    read = 1,
    write = 2,
    create = 4,
    truncate = 8,
    append = 16,
    create_new = 32,
}

pub struct DirEntry {
    pub name: string;
    pub kind: FileKind;
}

pub struct WalkEntry {
    pub path: string;
    pub kind: FileKind;
    pub depth: usize;
}

@ownership.owned
pub c struct File {
    raw: c_size_t;

    // Closing consumes this handle, including when the final flush fails.
    pub fn close(self: File): void ! FsError {
        file_close_raw(self.raw)!;
        return;
    }

    pub fn metadata(self: &File): Metadata ! FsError {
        return metadata_from_raw(file_metadata_raw(self.raw)!);
    }
}

impl File: io.Reader {
    fn read(self: &File, dest: []u8): usize ! io.IoError {
        return file_read_raw(self.raw, dest)!;
    }
}

impl File: io.Writer {
    fn write(self: &File, data: []const u8): usize ! io.IoError {
        return file_write_raw(self.raw, data)!;
    }
}

impl File: io.Flushable {
    fn flush(self: &File): void ! io.IoError {
        return;
    }
}

struct RawDirEntry {
    name: string;
    kind: FileKind;
}

struct RawWalkEntry {
    path: string;
    kind: FileKind;
    depth: usize;
}

@ownership.owned
pub struct Walker {
    raw: c_size_t;

    pub fn next(self: &Walker): ?WalkEntry ! FsError {
        const raw = walk_next_raw(self.raw)!;
        if raw is entry {
            return WalkEntry {
                path: entry.path,
                kind: entry.kind,
                depth: entry.depth
            };
        }
        return none;
    }
}

c struct RawMetadata {
    kind: i32;
    has_size: bool;
    size: u64;
    has_modified: bool;
    modified_ns: i64;
    permissions_kind: i32;
    unix_mode: u32;
    windows_readonly: bool;
}

pub extern c fn read_file(path: string): string ! FsError;
pub extern c fn read_bytes(path: string): [:]u8 ! FsError;
pub extern c fn canonicalize(path: string): string ! FsError;

type OwnedBytes = [:]u8;
type ByteSlice = []const u8;
type MutableByteSlice = []u8;

pub union FileReadData = string | [:]u8;
pub union FileWriteData = string | []const u8 | []u8;

pub fn read<T: FileReadData>(path: string): T ! FsError {
    if (T == string) {
        return try read_file(path);
    } else if (T == OwnedBytes) {
        return try read_bytes(path);
    } else {
        compile_error("std.fs.read supports string and [:]u8");
    }
}

fn metadata_from_raw(raw: RawMetadata): Metadata ! FsError {
    var kind = FileKind.other;
    if raw.kind == 0 {
        kind = FileKind.file;
    } else if raw.kind == 1 {
        kind = FileKind.dir;
    } else if raw.kind == 2 {
        kind = FileKind.symlink;
    }

    var permissions: Permissions = .windows(false);
    if raw.permissions_kind == 0 {
        permissions = .unix(unix_mode_from_bits(raw.unix_mode)!);
    } else {
        permissions = .windows(raw.windows_readonly);
    }

    var size: ?u64 = none;
    if raw.has_size {
        size = raw.size;
    }
    var modified_ns: ?i64 = none;
    if raw.has_modified {
        modified_ns = raw.modified_ns;
    }
    return Metadata {
        kind: kind,
        size: size,
        modified_ns: modified_ns,
        permissions: permissions
    };
}

pub fn metadata(path: string, follow_symlinks: bool = true): Metadata ! FsError {
    return metadata_from_raw(metadata_raw(path, follow_symlinks)!);
}

pub fn set_permissions(path: string, permissions: Permissions): void ! FsError {
    switch permissions {
        .unix(mode) => {
            set_permissions_raw(path, 0, unix_mode_bits(mode), false)!;
        }
        .windows(readonly) => {
            set_permissions_raw(path, 1, 0, readonly)!;
        }
    }
    return;
}

pub fn exists(path: string): bool ! FsError {
    const status = exists_status(path);
    if status == 0 {
        return false;
    }
    if status == 1 {
        return true;
    }
    if status == 2 {
        throw FsError.permission_denied;
    }
    if status == 3 {
        throw FsError.already_exists;
    }
    if status == 4 {
        throw FsError.invalid_path;
    }
    throw FsError.io_error;
}

pub fn open(path: string, mode: OpenMode = OpenMode.read): File ! FsError {
    const raw = file_open_raw(path, mode as u8)!;
    return File {
        raw: raw
    };
}

pub fn open_read(path: string): File ! FsError {
    return open(path, OpenMode.read);
}

// Creates or truncates a file. Call close to report any final flush failure.
pub fn open_write(path: string): File ! FsError {
    return open(path, OpenMode.write | OpenMode.create | OpenMode.truncate);
}

pub fn mkdir(path: string, recursive: bool = false): void ! FsError {
    make_dir_raw(path, recursive)!;
    return;
}

pub fn make_dir(path: string, recursive: bool = false): void ! FsError {
    try mkdir(path, recursive);
}

pub fn rmdir(path: string, recursive: bool = false): void ! FsError {
    remove_dir_raw(path, recursive)!;
    return;
}

pub fn remove_dir(path: string, recursive: bool = false): void ! FsError {
    try rmdir(path, recursive);
}

pub fn remove(path: string): void ! FsError {
    remove_file_raw(path)!;
    return;
}

pub fn copy(from: string, to: string, if_exists: CopyIfExists = CopyIfExists.error): u64 ! FsError {
    return copy_file_raw(from, to, if_exists == CopyIfExists.replace)!;
}

pub fn rename(from: string, to: string): void ! FsError {
    rename_raw(from, to)!;
    return;
}

pub fn walk(root: string): Walker ! FsError {
    return Walker {
        raw: walk_open_raw(root)!
    };
}

extern {
    c fn exists_status(path: string): c_int;
    c fn file_open_raw(path: string, mode: u8): c_size_t ! FsError;
    c fn file_read_raw(handle: c_size_t, dest: []u8): usize ! io.IoError;
    c fn file_write_raw(handle: c_size_t, data: []const u8): usize ! io.IoError;
    c fn file_close_raw(handle: c_size_t): void ! FsError;
    c fn file_flush_raw(handle: c_size_t): void ! io.IoError;
    c fn file_metadata_raw(handle: c_size_t): RawMetadata ! FsError;
    c fn metadata_raw(path: string, follow_symlinks: bool): RawMetadata ! FsError;
    c fn set_permissions_raw(path: string, permissions_kind: i32, unix_mode: u32, readonly: bool): void ! FsError;
    c fn copy_file_raw(from: string, to: string, replace: bool): u64 ! FsError;
    c fn write_bytes_raw(path: string, data: []const u8): void ! FsError;
    c fn open_dir(path: string): c_size_t ! FsError;
    c fn read_dir_next(handle: c_size_t): ?RawDirEntry ! FsError;
    c fn close_dir(handle: c_size_t): void;
    c fn walk_open_raw(root: string): c_size_t ! FsError;
    c fn walk_next_raw(handle: c_size_t): ?RawWalkEntry ! FsError;
    c fn walk_close_raw(handle: c_size_t): void;
    c fn make_dir_raw(path: string, recursive: bool): void ! FsError;
    c fn remove_dir_raw(path: string, recursive: bool): void ! FsError;
    c fn remove_file_raw(path: string): void ! FsError;
    c fn rename_raw(from: string, to: string): void ! FsError;
}

pub fn write_file(path: string, data: string): void ! FsError {
    write_bytes_raw(path, data.bytes())!;
    return;
}

pub fn write_bytes(path: string, data: []const u8): void ! FsError {
    write_bytes_raw(path, data)!;
    return;
}

pub fn write<T: FileWriteData>(path: string, data: T): void ! FsError {
    if (T == string) {
        try write_file(path, data);
    } else if (T == ByteSlice) {
        try write_bytes(path, data);
    } else if (T == MutableByteSlice) {
        try write_bytes(path, data);
    } else {
        compile_error("std.fs.write supports string and byte slices");
    }
}

pub fn ls(path: string = "."): List<DirEntry>!FsError {
    const handle = open_dir(path)!;
    defer close_dir(handle);
    var entries: List<DirEntry> = list<DirEntry>();
    var keep = true;
    while keep {
        const maybe_entry = read_dir_next(handle)!;
        if maybe_entry is entry {
            if entry.name != "." and entry.name != ".." {
                entries.push(DirEntry {
                    name: entry.name,
                    kind: entry.kind
                });
            }
        } else {
            keep = false;
        }
    }
    return entries;
}

pub fn list_dir(path: string = "."): List<DirEntry>!FsError {
    return try ls(path);
}
