const std = @import("std");
const compat = @import("cyna").compat;

const test_exec = @import("../support.zig");

const runCommand = test_exec.runCommand;
const runNativeFileExitCodeFast = test_exec.runNativeFileExitCodeFast;
const runNativeFileExitCodeWithArgv = test_exec.runNativeFileExitCodeWithArgv;

test "native std.fs exists catch bridges scalar C result" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var long_name: [256]u8 = undefined;
    @memset(&long_name, 'a');
    const source = try std.fmt.allocPrint(std.testing.allocator,
        \\import {{ exists }} from std.fs;
        \\fn main(): i32 {{
        \\    const present = exists(".") catch (code) => false;
        \\    const invalid = exists("{s}") catch (code) => false;
        \\    if present and not invalid {{ return 7; }}
        \\    return 1;
        \\}}
    , .{long_name});
    defer std.testing.allocator.free(source);
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = source });
    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);
    try std.testing.expectEqual(@as(i64, 7), try runNativeFileExitCodeFast(source_path));
}

test "native run supports hosted std.fs string and byte io" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    {
        const data = try compat.dirCreateFile(tmp.dir, "input.bin", .{});
        defer compat.closeFile(data);
        try compat.fileWriteAll(data, "ABC");
    }

    const input_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "input.bin");
    defer std.testing.allocator.free(input_path);
    const output_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(output_path);
    const written_path = try std.fs.path.join(std.testing.allocator, &.{ output_path, "written.bin" });
    defer std.testing.allocator.free(written_path);

    {
        const file = try compat.dirCreateFile(tmp.dir, "main.cy", .{});
        defer compat.closeFile(file);
        const source = try std.fmt.allocPrint(std.testing.allocator,
            \\import std.fs;
            \\import {{ FsError }} from std.fs;
            \\
            \\fn run(): i32!FsError {{
            \\    const text = try fs.read_file("{s}");
            \\    if text != "ABC" {{
            \\        return 1;
            \\    }}
            \\    const bytes = try fs.read_bytes("{s}");
            \\    if bytes[0] != 65 or bytes[1] != 66 or bytes[2] != 67 {{
            \\        return 2;
            \\    }}
            \\    const view = bytes[..];
            \\    if view.len() != 3 {{
            \\        return 3;
            \\    }}
            \\    try fs.write_bytes("{s}", view);
            \\    const written = try fs.read_file("{s}");
            \\    if written != "ABC" {{
            \\        return 4;
            \\    }}
            \\    return 42;
            \\}}
            \\
            \\fn main(): i32 {{
            \\    const code = run() catch (problem) {{
            \\        const ignored = problem;
            \\        return 99;
            \\    }};
            \\    return code;
            \\}}
            \\
        , .{ input_path, input_path, written_path, written_path });
        defer std.testing.allocator.free(source);
        try compat.fileWriteAll(file, source);
    }

    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    try std.testing.expectEqual(@as(i64, 42), try runNativeFileExitCodeFast(source_path));
}

test "native std.fs read_bytes handles an empty file and a missing file" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    {
        const empty = try compat.dirCreateFile(tmp.dir, "empty.bin", .{});
        compat.closeFile(empty);
    }
    const empty_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "empty.bin");
    defer std.testing.allocator.free(empty_path);
    const source = try std.fmt.allocPrint(std.testing.allocator,
        \\import std.fs;
        \\fn main(): i32 {{
        \\    const data = fs.read_bytes("{s}") catch (code) {{ return 1; }};
        \\    if data.len() != 0 {{ return 2; }}
        \\    const missing = fs.read_bytes("{s}.missing") catch (code) {{ return 0; }};
        \\    return missing.len() as i32 + 3;
        \\}}
    , .{ empty_path, empty_path });
    defer std.testing.allocator.free(source);
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "empty_read.cy", .data = source });
    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "empty_read.cy");
    defer std.testing.allocator.free(source_path);
    try std.testing.expectEqual(@as(i64, 0), try runNativeFileExitCodeFast(source_path));
}

test "native std.fs releases owned path arguments" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "input.txt", .data = "ABC" });

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const input_path = try std.fs.path.join(std.testing.allocator, &.{ root, "input.txt" });
    defer std.testing.allocator.free(input_path);
    const output_path = try std.fs.path.join(std.testing.allocator, &.{ root, "owned-output.txt" });
    defer std.testing.allocator.free(output_path);
    const dir_path = try std.fs.path.join(std.testing.allocator, &.{ root, "owned-dir" });
    defer std.testing.allocator.free(dir_path);

    const source = try std.fmt.allocPrint(std.testing.allocator,
        \\import std.fs;
        \\import {{ FsError }} from std.fs;
        \\
        \\fn owned(raw: []const u8): string!Utf8Error {{
        \\    return string.from(raw);
        \\}}
        \\
        \\fn run(): i32!FsError {{
        \\    const exists_path = owned("{s}".bytes()) catch (problem) {{
        \\        const ignored = problem;
        \\        return 9;
        \\    }};
        \\    const found = try fs.exists(exists_path);
        \\    if found == false {{
        \\        return 3;
        \\    }}
        \\
        \\    const input_path = owned("{s}".bytes()) catch (problem) {{
        \\        const ignored = problem;
        \\        return 9;
        \\    }};
        \\    const text = try fs.read<string>(input_path);
        \\    if text != "ABC" {{
        \\        return 1;
        \\    }}
        \\
        \\    const bytes_path = owned("{s}".bytes()) catch (problem) {{
        \\        const ignored = problem;
        \\        return 9;
        \\    }};
        \\    const bytes = try fs.read<[:]u8>(bytes_path);
        \\    if bytes.len() != 3 {{
        \\        return 2;
        \\    }}
        \\
        \\    const output_path = owned("{s}".bytes()) catch (problem) {{
        \\        const ignored = problem;
        \\        return 9;
        \\    }};
        \\    try fs.write(output_path, bytes[..]);
        \\
        \\    const dir_path = owned("{s}".bytes()) catch (problem) {{
        \\        const ignored = problem;
        \\        return 9;
        \\    }};
        \\    try fs.make_dir(dir_path);
        \\
        \\    const list_path = owned("{s}".bytes()) catch (problem) {{
        \\        const ignored = problem;
        \\        return 9;
        \\    }};
        \\    const entries = try fs.list_dir(list_path);
        \\    if entries.len() == 0 {{
        \\        return 4;
        \\    }}
        \\    return 42;
        \\}}
        \\
        \\fn main(): i32 {{
        \\    const code = run() catch (problem) {{
        \\        const ignored = problem;
        \\        return 99;
        \\    }};
        \\    return code;
        \\}}
        \\
    , .{ input_path, input_path, input_path, output_path, dir_path, root });
    defer std.testing.allocator.free(source);

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = source });
    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    try std.testing.expectEqual(@as(i64, 42), try runNativeFileExitCodeFast(source_path));
}

test "hosted std.fs whole-file reads return runtime-owned data" {
    const source = try compat.readFileAlloc(std.testing.allocator, "packages/std/src/std_fs.c", 128 * 1024);
    defer std.testing.allocator.free(source);

    const text_start = std.mem.indexOf(u8, source, "CynaResultStringFsError cyna_std_fs_read_file(") orelse return error.TestUnexpectedResult;
    const bytes_start = std.mem.indexOf(u8, source, "CynaResultBytesFsError cyna_std_fs_read_bytes(") orelse return error.TestUnexpectedResult;
    const write_start = std.mem.indexOf(u8, source, "CynaResultVoidFsError cyna_std_fs_write_bytes_raw(") orelse return error.TestUnexpectedResult;
    try std.testing.expect(text_start < bytes_start and bytes_start < write_start);

    const text_body = source[text_start..bytes_start];
    const bytes_body = source[bytes_start..write_start];
    try std.testing.expect(std.mem.indexOf(u8, text_body, "cyna_runtime_string_new_uninit(size)") != null);
    try std.testing.expect(std.mem.indexOf(u8, text_body, "cyna_std_fs_result_string_ok(value)") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes_body, "cyna_new_bytes_dense(size)") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes_body, "cyna_std_fs_result_bytes_ok(dense)") != null);
    try std.testing.expect(std.mem.indexOf(u8, text_body, "malloc(") == null);
    try std.testing.expect(std.mem.indexOf(u8, bytes_body, "malloc(") == null);
}

test "native std.fs read_file strings survive list copies" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    {
        const data = try compat.dirCreateFile(tmp.dir, "input.txt", .{});
        defer compat.closeFile(data);
        try compat.fileWriteAll(data, "ABC");
    }

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const input_path = try std.fs.path.join(std.testing.allocator, &.{ root, "input.txt" });
    defer std.testing.allocator.free(input_path);

    const source = try std.fmt.allocPrint(std.testing.allocator,
        \\import std.fs;
        \\import {{ FsError }} from std.fs;
        \\
        \\fn run(): i32!FsError {{
        \\    var values: List<string> = list<string>();
        \\    const text = try fs.read_file("{s}");
        \\    values.push(text);
        \\    const copied = values[0];
        \\    if text == "ABC" and copied == "ABC" {{
        \\        return 42;
        \\    }}
        \\    return 1;
        \\}}
        \\
        \\fn main(): i32 {{
        \\    const code = run() catch (problem) {{
        \\        const ignored = problem;
        \\        return 99;
        \\    }};
        \\    return code;
        \\}}
        \\
    , .{input_path});
    defer std.testing.allocator.free(source);

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = source });
    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    try std.testing.expectEqual(@as(i64, 42), try runNativeFileExitCodeFast(source_path));
}

test "native std.fs read_file strings survive set membership" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    {
        const data = try compat.dirCreateFile(tmp.dir, "input.txt", .{});
        defer compat.closeFile(data);
        try compat.fileWriteAll(data, "ABC");
    }

    const root = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const input_path = try std.fs.path.join(std.testing.allocator, &.{ root, "input.txt" });
    defer std.testing.allocator.free(input_path);

    const source = try std.fmt.allocPrint(std.testing.allocator,
        \\import std.fs;
        \\import {{ FsError }} from std.fs;
        \\
        \\fn run(): i32!FsError {{
        \\    var names: Set<string> = set<string>();
        \\    const text = try fs.read_file("{s}");
        \\    names.add(text);
        \\    if names.contains(text) and names.contains("ABC") {{
        \\        return 42;
        \\    }}
        \\    return 1;
        \\}}
        \\
        \\fn main(): i32 {{
        \\    const code = run() catch (problem) {{
        \\        const ignored = problem;
        \\        return 99;
        \\    }};
        \\    return code;
        \\}}
        \\
    , .{input_path});
    defer std.testing.allocator.free(source);

    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = source });
    const source_path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(source_path);

    try std.testing.expectEqual(@as(i64, 42), try runNativeFileExitCodeFast(source_path));
}
