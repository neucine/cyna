const std = @import("std");
const compat = @import("cyna").compat;
const completion = @import("cyna").lsp.completion;

const Position = struct {
    line: usize,
    character: usize,
};

test "lsp completion provides visible bindings and module symbols" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const text =
        \\struct User {
        \\    id: i32;
        \\}
        \\enum Mode {
        \\    read;
        \\    write;
        \\}
        \\fn helper(value: i32): i32 { return value; }
        \\fn main(user: User): i32 {
        \\    const count: i32 = 1;
        \\    return 0;
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    const position = positionAt(text, "return 0", 4);
    const json = try completion.completionJson(std.testing.allocator, path, text, position.line, position.character);
    defer std.testing.allocator.free(json);

    try expectLabel(json, "user");
    try expectLabel(json, "count");
    try expectLabel(json, "helper");
    try expectLabel(json, "User");
    try expectLabel(json, "Mode");
    try expectLabel(json, "fn");
}

test "lsp completion resolves imported module namespaces" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{
        .sub_path = "util.cy",
        .data =
        \\pub struct User {
        \\    pub name: string;
        \\}
        \\pub fn answer(): i32 { return 42; }
        \\fn hidden(): i32 { return 0; }
        \\
        ,
    });
    const text =
        \\import .util;
        \\fn main(): void {
        \\    util.
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    const position = positionAt(text, "util.", "util.".len);
    const json = try completion.completionJson(std.testing.allocator, path, text, position.line, position.character);
    defer std.testing.allocator.free(json);

    try expectLabel(json, "answer");
    try expectLabel(json, "User");
    try expectMissingLabel(json, "hidden");
}

test "lsp completion resolves struct fields and methods after a dot" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const text =
        \\struct User {
        \\    name: string;
        \\    id: i32;
        \\    fn greet(self: User): void { return; }
        \\}
        \\fn main(user: User): void {
        \\    user.
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    const position = positionAt(text, "user.", "user.".len);
    const json = try completion.completionJson(std.testing.allocator, path, text, position.line, position.character);
    defer std.testing.allocator.free(json);

    try expectLabel(json, "name");
    try expectLabel(json, "id");
    try expectLabel(json, "greet");
    try expectMissingLabel(json, "main");
}

test "lsp completion resolves inferred local struct literals" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const text =
        \\struct User {
        \\    name: string;
        \\}
        \\fn main(): void {
        \\    const user = User { name: "Ada" };
        \\    user.
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    const position = positionAt(text, "user.", "user.".len);
    const json = try completion.completionJson(std.testing.allocator, path, text, position.line, position.character);
    defer std.testing.allocator.free(json);

    try expectLabel(json, "name");
}

test "lsp completion resolves inferred local function results" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    const text =
        \\struct User {
        \\    name: string;
        \\}
        \\fn make_user(): User {
        \\    return User { name: "Ada" };
        \\}
        \\fn main(): void {
        \\    const user = make_user();
        \\    user.
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    const position = positionAt(text, "user.", "user.".len);
    const json = try completion.completionJson(std.testing.allocator, path, text, position.line, position.character);
    defer std.testing.allocator.free(json);

    try expectLabel(json, "name");
}

test "lsp completion resolves enum cases and selected imports" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try compat.dirWriteFile(tmp.dir, .{
        .sub_path = "util.cy",
        .data =
        \\pub enum Mode {
        \\    read;
        \\    write;
        \\}
        \\pub struct User {
        \\    pub name: string;
        \\}
        \\
        ,
    });
    const enum_text =
        \\import { User } from .util;
        \\enum LocalMode {
        \\    fast;
        \\}
        \\fn main(user: User): void {
        \\    LocalMode.
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = enum_text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    const enum_position = positionAt(enum_text, "LocalMode.", "LocalMode.".len);
    const enum_json = try completion.completionJson(
        std.testing.allocator,
        path,
        enum_text,
        enum_position.line,
        enum_position.character,
    );
    defer std.testing.allocator.free(enum_json);
    try expectLabel(enum_json, "fast");

    const member_text =
        \\import { User } from .util;
        \\fn main(user: User): void {
        \\    user.
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = member_text });
    const member_position = positionAt(member_text, "user.", "user.".len);
    const member_json = try completion.completionJson(
        std.testing.allocator,
        path,
        member_text,
        member_position.line,
        member_position.character,
    );
    defer std.testing.allocator.free(member_json);
    try expectLabel(member_json, "name");
}

test "lsp completion falls back to keywords when source cannot load" {
    const text = "fn main(): void {\n    ret\n}\n";
    const position = positionAt(text, "ret", 3);
    const json = try completion.completionJson(
        std.testing.allocator,
        "/definitely/missing/completion.cy",
        text,
        position.line,
        position.character,
    );
    defer std.testing.allocator.free(json);

    try expectLabel(json, "return");
    try expectLabel(json, "fn");
}

fn positionAt(text: []const u8, needle: []const u8, delta: usize) Position {
    const index = std.mem.indexOf(u8, text, needle).? + delta;
    var line: usize = 0;
    var line_start: usize = 0;
    for (text[0..index], 0..) |byte, offset| {
        if (byte == '\n') {
            line += 1;
            line_start = offset + 1;
        }
    }
    return .{ .line = line, .character = index - line_start };
}

fn expectLabel(json: []const u8, label: []const u8) !void {
    const needle = try std.fmt.allocPrint(std.testing.allocator, "\"label\":\"{s}\"", .{label});
    defer std.testing.allocator.free(needle);
    try std.testing.expect(std.mem.indexOf(u8, json, needle) != null);
}

fn expectMissingLabel(json: []const u8, label: []const u8) !void {
    const needle = try std.fmt.allocPrint(std.testing.allocator, "\"label\":\"{s}\"", .{label});
    defer std.testing.allocator.free(needle);
    try std.testing.expect(std.mem.indexOf(u8, json, needle) == null);
}
