const std = @import("std");
const presentation = @import("cyna").lsp.presentation;
const selection_range = @import("cyna").lsp.selection_range;

test "lsp selection ranges expand from token through syntax and line" {
    const text =
        \\fn add(a: i32, b: i32): i32 {
        \\    return a + b;
        \\}
        \\fn main(): i32 {
        \\    return add(1, 2);
        \\}
        \\
    ;
    const offset = std.mem.indexOf(u8, text, "add(1").?;
    const position = presentation.positionAt(text, offset).?;
    const json = try selection_range.rangesJson(std.testing.allocator, text, &.{position});
    defer std.testing.allocator.free(json);

    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    const first = parsed.value.array.items[0];
    try expectRangeText(text, first, "add");

    const parent = first.object.get("parent").?;
    try expectRangeText(text, parent, "add(1, 2)");

    const line = parent.object.get("parent").?;
    try expectRangeText(text, line, "    return add(1, 2);");
}

test "lsp selection ranges stay useful inside unfinished code" {
    const text = "fn main(): void {\n    call(1,\n";
    const offset = std.mem.indexOf(u8, text, "1,").?;
    const position = presentation.positionAt(text, offset).?;
    const json = try selection_range.rangesJson(std.testing.allocator, text, &.{position});
    defer std.testing.allocator.free(json);

    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, json, .{});
    defer parsed.deinit();
    const first = parsed.value.array.items[0];
    try expectRangeText(text, first, "1");

    var range = first;
    var saw_call = false;
    while (range.object.get("parent")) |parent| {
        const text_for_range = rangeText(text, parent);
        if (std.mem.eql(u8, text_for_range, "call(1,")) saw_call = true;
        range = parent;
    }
    try std.testing.expect(saw_call);
}

fn expectRangeText(text: []const u8, value: std.json.Value, expected: []const u8) !void {
    try std.testing.expectEqualStrings(expected, rangeText(text, value));
}

fn rangeText(text: []const u8, value: std.json.Value) []const u8 {
    const range = value.object.get("range").?.object;
    const start = range.get("start").?.object;
    const end = range.get("end").?.object;
    const start_offset = offsetAt(
        text,
        @intCast(start.get("line").?.integer),
        @intCast(start.get("character").?.integer),
    );
    const end_offset = offsetAt(
        text,
        @intCast(end.get("line").?.integer),
        @intCast(end.get("character").?.integer),
    );
    return text[start_offset..end_offset];
}

fn offsetAt(text: []const u8, line: usize, character: usize) usize {
    var current_line: usize = 0;
    var line_start: usize = 0;
    var index: usize = 0;
    while (index < text.len and current_line < line) : (index += 1) {
        if (text[index] == '\n') {
            current_line += 1;
            line_start = index + 1;
        }
    }
    return line_start + character;
}
