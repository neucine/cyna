# std.fs

`std.fs` provides files and directories. Process streams live in `std.io`.

Available on macOS arm64, Linux x86-64, and Windows x86-64.

```cyna
import {
    CopyIfExists, DirEntry, File, FileKind, FsError, Metadata, OpenMode,
    Permissions, UnixMode, WalkEntry, Walker,
} from std.fs;
```

## Types

### `FileKind`

`FileKind` has the cases `file`, `dir`, `symlink`, and `other`. `ls` reports
the directory entry itself, so a symbolic link is `FileKind.symlink` even when
it points to a file or directory.

### `DirEntry`

| Field | Type | Meaning |
| --- | --- | --- |
| `name` | `string` | Entry name. |
| `kind` | `FileKind` | Directory entry kind. |

### `WalkEntry`

An entry produced by `walk`.

| Field | Type | Meaning |
| --- | --- | --- |
| `path` | `string` | Entry path, rooted at the caller's `walk` argument. |
| `kind` | `FileKind` | Directory entry kind. |
| `depth` | `usize` | Traversal depth. The root is zero and direct children are one. |

`WalkEntry` does not read size, timestamps, or permissions. Call
`metadata(entry.path)` when those values are needed.

### `UnixMode`

`UnixMode` is a `u32` flags type containing the owner, group, and other
read/write/execute bits plus setuid, setgid, and sticky. Construct it from a
familiar mode value with:

```cyna
const mode = try unix_mode_from_bits(0o640);
const bits = unix_mode_bits(mode);
```

`unix_mode_from_bits` reports `FsError.invalid_mode` when a bit outside
`0o7777` is set. Module functions are used instead of `UnixMode.from_bits`
because Cyna does not yet support namespace functions on `flags` types.

### `Permissions`

`Permissions` is a union with two represented forms:

```cyna
.unix(mode: UnixMode)
.windows(readonly: bool)
```

Metadata returns the form used by the host. It is a permission snapshot, not a
prediction that the current caller can open the path. ACLs and ownership are
not represented.

### `CopyIfExists`

`CopyIfExists` chooses how `copy` handles an existing destination:

| Case | Meaning |
| --- | --- |
| `error` | Return `FsError.already_exists`. This is the default. |
| `replace` | Copy to a temporary file in the destination directory, then rename it over the destination. |

### `Metadata`

| Field | Type | Meaning |
| --- | --- | --- |
| `kind` | `FileKind` | Kind of the inspected path or link target. |
| `size` | `?u64` | Content size for a regular file; `none` for other kinds. |
| `modified_ns` | `?i64` | Last modification time in Unix-epoch nanoseconds, or `none` if unavailable or outside the representable range. |
| `permissions` | `Permissions` | Host-specific represented permission settings. |

### `File`

An owned file handle. It implements `std.io.Reader` and `std.io.Writer`.
The open mode controls what the operating system allows; reading from a
write-only file or writing to a read-only file fails through `std.io`.

### `Walker`

An owned incremental directory walker. It closes its open directory handles
when traversal finishes, when `next` fails, or when the walker leaves scope
early. Callers do not close it explicitly.

### `OpenMode`

`OpenMode` is a flags type. Combine members with `|`.

| Member | Value | Meaning |
| --- | --- | --- |
| `read` | 1 | Open for reading. |
| `write` | 2 | Open for writing. |
| `create` | 4 | Create the file when it does not exist. |
| `truncate` | 8 | Truncate an existing file. Requires `write`. |
| `append` | 16 | Write at the end of the file. Requires `write`. |
| `create_new` | 32 | Create a new file and fail if it already exists. Requires `write` and cannot be combined with `create` or `truncate`. |

At least one of `read` or `write` is required. `create`, `truncate`, `append`,
and `create_new` require `write`. Invalid combinations return
`FsError.invalid_mode`.

## Static functions

Call these through the module or an imported name.

Use `read<T>`, `write`, `make_dir`, `list_dir`, and `remove_dir` for new code. The earlier names remain available for existing callers. For example:

```cyna
const text = fs.read<string>("notes.txt")!;
fs.write("copy.txt", text)!;
const bytes = fs.read<[:]u8>("image.bin")!;
fs.write("image-copy.bin", bytes[..])!;
```

| Function | Signature | Description |
| --- | --- | --- |
| `read<T>` | `fn read<T: FileReadData>(path: string): T ! FsError` | Reads UTF-8 text with `T = string`, or owned bytes with `T = [:]u8`. Other types fail at compile time. |
| `read_file` | `fn read_file(path: string): string ! FsError` | Reads a file as UTF-8 text. Returns `FsError.invalid_utf8` for malformed contents; use `read_bytes` for binary data. |
| `read_bytes` | `fn read_bytes(path: string): [:]u8 ! FsError` | Reads a file as owned dense bytes. |
| `canonicalize` | `fn canonicalize(path: string): string ! FsError` | Resolves an existing path to an absolute filesystem path and follows symbolic links. |
| `write<T>` | `fn write<T: FileWriteData>(path: string, data: T): void ! FsError` | Replaces a file with a string or a byte slice. The data type is inferred. |
| `write_file` | `fn write_file(path: string, data: string): void ! FsError` | Replaces a file with string contents. |
| `write_bytes` | `fn write_bytes(path: string, data: []const u8): void ! FsError` | Replaces a file with byte-slice contents. |
| `exists` | `fn exists(path: string): bool ! FsError` | Reports whether a path exists. |
| `open` | `fn open(path: string, mode: OpenMode = OpenMode.read): File ! FsError` | Opens a file with the given mode. |
| `open_read` | `fn open_read(path: string): File ! FsError` | Opens a file for reading. |
| `open_write` | `fn open_write(path: string): File ! FsError` | Creates or truncates a file for writing. |
| `metadata` | `fn metadata(path: string, follow_symlinks: bool = true): Metadata ! FsError` | Queries kind, regular-file size, modification time, and represented permissions. |
| `set_permissions` | `fn set_permissions(path: string, permissions: Permissions): void ! FsError` | Applies represented Unix mode bits or the Windows read-only attribute. |
| `make_dir` | `fn make_dir(path: string, recursive: bool = false): void ! FsError` | Creates a directory, including missing parents when `recursive = true`. |
| `mkdir` | `fn mkdir(path: string, recursive: bool = false): void ! FsError` | Creates a directory. With `recursive = true`, creates missing parents and succeeds when the final directory exists. |
| `list_dir` | `fn list_dir(path: string = "."): List<DirEntry> ! FsError` | Lists directory entries in unspecified order. |
| `ls` | `fn ls(path: string = "."): List<DirEntry> ! FsError` | Lists directory entries. Entry order is unspecified. |
| `walk` | `fn walk(root: string): Walker ! FsError` | Starts an owned depth-first traversal rooted at `root`. |
| `remove_dir` | `fn remove_dir(path: string, recursive: bool = false): void ! FsError` | Removes an empty directory, or its contents too when `recursive = true`. |
| `rmdir` | `fn rmdir(path: string, recursive: bool = false): void ! FsError` | Removes an empty directory. With `recursive = true`, removes its contents first. |
| `remove` | `fn remove(path: string): void ! FsError` | Removes one file or symbolic-link entry. A missing path returns `FsError.not_found`. |
| `copy` | `fn copy(from: string, to: string, if_exists: CopyIfExists = CopyIfExists.error): u64 ! FsError` | Copies one regular file and returns the byte count. |
| `rename` | `fn rename(from: string, to: string): void ! FsError` | Moves a file, directory, or symbolic link to a new path on the same filesystem. Replaces a destination file, but rejects an existing destination directory. |

`remove` acts on the directory entry itself. A symbolic link is removed without
removing its target. Use `remove_dir` for a directory. The function does not check
`exists` first, so a missing path is reported from the removal operation.

`metadata` follows symbolic links by default. With `follow_symlinks = false`,
it reports the link entry instead. A dangling link therefore returns
`FsError.not_found` by default and a `FileKind.symlink` metadata value when it
is not followed.

`canonicalize` requires every path component, including the final component,
to exist and resolve. It returns an absolute host path and follows every
symbolic link to the filesystem object. Unlike `std.path.normalize`, it
accesses the filesystem and is not a reversible spelling cleanup. On Windows,
the result uses backslashes and retains an extended namespace form when an
ordinary path would not identify the same object.

`walk` yields the root first, then traverses depth first. A directory is
yielded before its children, and siblings use host enumeration order. Symbolic
links are yielded as `FileKind.symlink` and are not followed. The walker keeps
one open directory handle per active ancestor and does not impose a Cyna depth
or handle-count limit; a host resource limit can still fail `next`.

An error from `next` ends the traversal. Later calls return `none`, so a
caller cannot accidentally treat the remaining entries as a continuation
after a failed step. `walk` itself fails when it cannot inspect or open the
root as needed.

`set_permissions` follows symbolic links. Passing `.windows` permissions on a
Unix host or `.unix` permissions on Windows returns `FsError.unsupported`.
`modified_ns` uses the Unix wall-clock epoch, not the monotonic clock. It may be
`none` when a host cannot provide a time that fits the documented range.

`copy` accepts a regular source file and copies its contents and represented
permissions. A source symbolic link is followed. Pipes, devices, directories,
and other non-regular sources fail instead of being streamed. The destination
must be the exact file path; an existing directory returns
`FsError.is_directory` rather than becoming a directory containing a copy.

By default, `copy` creates the destination exclusively and reports
`FsError.already_exists` when any entry already exists there, including a
symbolic link. `CopyIfExists.replace` writes and closes a temporary file in the
destination directory before replacing the destination entry. Replacing a
symbolic link replaces the link itself and leaves its old target untouched.
Replacement does not promise atomic visibility or crash durability on every
host or filesystem.

If a non-replacing copy fails, the incomplete destination created by that call
is removed where possible. `copy` does not preserve timestamps, ACLs, or
ownership.

`rename` changes directory entries. If `from` is a symbolic link, it moves
the link; if `to` is a symbolic link, it replaces that link rather than its
target. It does not copy across filesystems. Open-file restrictions and
replacement permissions depend on the host. Neither atomicity on every
filesystem nor crash durability is promised.

Directory-entry names with invalid native text are returned with `�` in place
of invalid sequences. Such a name may not identify the original entry when
passed back to a filesystem function. Lossless native paths are planned
separately.

## Instance methods

### `File`

| Method | Signature | Description |
| --- | --- | --- |
| `read` | `fn read(self: &File, dest: []u8): usize ! io.IoError` | Reads through `std.io.Reader`. |
| `write` | `fn write(self: &File, data: []const u8): usize ! io.IoError` | Writes through `std.io.Writer`. |
| `metadata` | `fn metadata(self: &File): Metadata ! FsError` | Queries the opened file handle rather than resolving its original path again. |
| `close` | `fn close(self: File): void ! FsError` | Flushes and closes the file. This consumes the handle. |

### `Walker`

| Method | Signature | Description |
| --- | --- | --- |
| `next` | `fn next(self: &Walker): ?WalkEntry ! FsError` | Returns the next entry, `none` after completion, or a terminal traversal error. |

## Errors

| Error | Meaning |
| --- | --- |
| `FsError.not_found` | The path does not exist. |
| `FsError.permission_denied` | The caller lacks access. |
| `FsError.already_exists` | The path already exists. |
| `FsError.invalid_path` | The path is not valid for the host. |
| `FsError.io_error` | Another I/O failure occurred. |
| `FsError.invalid_mode` | The `OpenMode` flags do not describe a valid open intent. |
| `FsError.invalid_utf8` | `read_file` found bytes that are not valid UTF-8. Use `read_bytes` for binary data. |
| `FsError.cross_device` | A rename would cross filesystem or volume boundaries. |
| `FsError.unsupported` | The requested permission model is not available on this host. |
| `FsError.is_directory` | A single-file operation named a directory. |
| `FsError.not_regular_file` | A single-file operation named a device, pipe, or other non-regular entry. |
| `FsError.not_directory` | An intermediate path component is not a directory. |
| `FsError.too_many_symlinks` | Resolving symbolic links encountered a cycle or the host limit. |

## Example

```cyna
import std.io;
import { FsError, OpenMode, open } from std.fs;

fn save(path: string, data: []const u8): void ! FsError {
    var file = try open(path, OpenMode.write | OpenMode.create | OpenMode.truncate);
    io.write_all(&file, data) catch (write_problem) {
        file.close() catch (close_problem) {
            return FsError.io_error;
        };
        return FsError.io_error;
    };
    try file.close();
    return;
}
```

Use the whole-file helpers for small files. For larger streams, open a `File`
and use the [std.io](std-io.md) protocols.

For a large directory tree, consume it incrementally:

```cyna
import { FsError, walk } from std.fs;

fn print_paths(root: string): void ! FsError {
    var walker = try walk(root);
    while true {
        const maybe_entry = try walker.next();
        if maybe_entry is entry {
            println(entry.path);
        } else {
            break;
        }
    }
    return;
}
```

`open_write(path)` is shorthand for `open(path, OpenMode.write |
OpenMode.create | OpenMode.truncate)`. To append without truncating, use
`OpenMode.write | OpenMode.create | OpenMode.append`.
