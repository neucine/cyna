const std = @import("std");
const call_hierarchy = @import("cyna").lsp.call_hierarchy;
const compat = @import("cyna").compat;
const session_mod = @import("cyna").lsp.session;

const Position = struct {
    line: usize,
    character: usize,
};

test "lsp call hierarchy resolves incoming and outgoing calls" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\fn leaf(value: i32): i32 { return value + 1; }
        \\fn middle(value: i32): i32 { return leaf(value); }
        \\fn root(): i32 { return middle(1); }
        \\fn main(): i32 { return root(); }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/call-hierarchy/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const position = positionAt(text, "fn middle", "fn ".len);
    const prepared = try call_hierarchy.prepareJson(
        std.testing.allocator,
        snapshot,
        position.line,
        position.character,
        uri,
    );
    defer std.testing.allocator.free(prepared);
    const prepared_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, prepared, .{});
    defer prepared_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), prepared_value.value.array.items.len);
    const item = prepared_value.value.array.items[0].object;
    try std.testing.expectEqualStrings("middle", item.get("name").?.string);

    const incoming = try call_hierarchy.incomingCallsJson(
        std.testing.allocator,
        snapshot,
        .{ .module_name = "main", .owner = null, .name = "middle" },
        uri,
    );
    defer std.testing.allocator.free(incoming);
    const incoming_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, incoming, .{});
    defer incoming_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), incoming_value.value.array.items.len);
    try std.testing.expectEqualStrings(
        "root",
        incoming_value.value.array.items[0].object.get("from").?.object.get("name").?.string,
    );

    const outgoing = try call_hierarchy.outgoingCallsJson(
        std.testing.allocator,
        snapshot,
        .{ .module_name = "main", .owner = null, .name = "middle" },
        uri,
    );
    defer std.testing.allocator.free(outgoing);
    const outgoing_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, outgoing, .{});
    defer outgoing_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), outgoing_value.value.array.items.len);
    try std.testing.expectEqualStrings(
        "leaf",
        outgoing_value.value.array.items[0].object.get("to").?.object.get("name").?.string,
    );
}

test "lsp call hierarchy resolves calls across modules" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const util_text =
        \\pub fn helper(value: i32): i32 { return value + 1; }
        \\
    ;
    const main_text =
        \\import .util;
        \\fn caller(): i32 { return util.helper(1); }
        \\fn main(): i32 { return caller(); }
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "util.cy", .data = util_text });
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = main_text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/call-hierarchy-cross/main.cy";
    _ = try session.putDocument(uri, 1, main_text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;
    const incoming = try call_hierarchy.incomingCallsJson(
        std.testing.allocator,
        snapshot,
        .{ .module_name = "util", .owner = null, .name = "helper" },
        uri,
    );
    defer std.testing.allocator.free(incoming);
    const incoming_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, incoming, .{});
    defer incoming_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), incoming_value.value.array.items.len);
    try std.testing.expectEqualStrings(
        "caller",
        incoming_value.value.array.items[0].object.get("from").?.object.get("name").?.string,
    );
}

test "lsp call hierarchy resolves method calls" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const text =
        \\struct Counter {
        \\    value: i32;
        \\    fn get(self: &const Counter): i32 { return self.value; }
        \\}
        \\fn use_counter(counter: &const Counter): i32 { return counter.get(); }
        \\fn main(): i32 {
        \\    const counter = Counter { value: 1 };
        \\    return use_counter(&counter);
        \\}
        \\
    ;
    try compat.dirWriteFile(tmp.dir, .{ .sub_path = "main.cy", .data = text });
    const path = try compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "main.cy");
    defer std.testing.allocator.free(path);

    var session = session_mod.Session.init(std.testing.allocator);
    defer session.deinit();
    const uri = "file:///workspace/call-hierarchy-method/main.cy";
    _ = try session.putDocument(uri, 1, text);
    const snapshot = (try session.semanticDocument(uri, path, true)).?;

    const incoming = try call_hierarchy.incomingCallsJson(
        std.testing.allocator,
        snapshot,
        .{ .module_name = "main", .owner = "Counter", .name = "get" },
        uri,
    );
    defer std.testing.allocator.free(incoming);
    const incoming_value = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, incoming, .{});
    defer incoming_value.deinit();
    try std.testing.expectEqual(@as(usize, 1), incoming_value.value.array.items.len);
    try std.testing.expectEqualStrings(
        "use_counter",
        incoming_value.value.array.items[0].object.get("from").?.object.get("name").?.string,
    );
    try std.testing.expectEqual(
        @as(i64, 12),
        incoming_value.value.array.items[0].object.get("from").?.object.get("kind").?.integer,
    );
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
