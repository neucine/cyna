const std = @import("std");

const helpers = @import("../../helpers.zig");

fn bytesLiteral(allocator: std.mem.Allocator, text: []const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '[');
    for (text, 0..) |byte, index| {
        if (index != 0) try out.append(allocator, ',');
        var buffer: [16]u8 = undefined;
        const rendered = try std.fmt.bufPrint(&buffer, "{d}", .{byte});
        try out.appendSlice(allocator, rendered);
    }
    try out.append(allocator, ']');
    return out.toOwnedSlice(allocator);
}

test "std.json round-trips nested values and exposes ordered accessors" {
    const allocator = std.testing.allocator;
    const json_text = "{\"name\":\"Ada\",\"items\":[true,null,1.5e2],\"nested\":{\"x\":-0}}";
    const input = try bytesLiteral(allocator, json_text);
    defer allocator.free(input);
    const expected = try bytesLiteral(allocator, json_text);
    defer allocator.free(expected);

    const source = try std.fmt.allocPrint(allocator,
        \\import std.json;
        \\
        \\fn owned(raw: []const u8): string!Utf8Error {{
        \\    return string.from(raw);
        \\}}
        \\
        \\fn main(): i32 {{
        \\    var input: [:]u8 = {s};
        \\    var expected: [:]u8 = {s};
        \\    const expected_text = owned(expected[..]) catch (problem) {{
        \\        const ignored = problem;
        \\        return 31;
        \\    }};
        \\    const value = json.parse(input[..]) catch (problem) {{
        \\        return (problem as i32) + 10;
        \\    }};
        \\        const encoded = json.stringify(&value, false);
        \\        if encoded != expected_text {{
        \\            return 1;
        \\        }}
        \\        switch value {{
        \\        .object(object) => {{
        \\            if object.len() != 3 {{
        \\                return 2;
        \\            }}
        \\            if not object.contains("items") or object.find_index("items") == none {{
        \\                return 3;
        \\            }}
        \\            switch object["name"] {{
        \\            .string(name) => {{
        \\                if name != "Ada" {{
        \\                    return 4;
        \\                }}
        \\            }}
        \\            _ => {{
        \\                return 5;
        \\            }}
        \\            }}
        \\            switch object["items"] {{
        \\            .array(items) => {{
        \\                if items.len() != 3 {{
        \\                    return 6;
        \\                }}
        \\                switch items[1] {{
        \\                .null => {{
        \\                }}
        \\                _ => {{
        \\                    return 7;
        \\                }}
        \\                }}
        \\            }}
        \\            _ => {{
        \\                return 8;
        \\            }}
        \\            }}
        \\        }}
        \\        _ => {{
        \\            return 9;
        \\        }}
        \\        }}
        \\        return 42;
        \\}}
        \\
    , .{ input, expected });
    defer allocator.free(source);

    try helpers.expectNativeSourceExitCode(allocator, "std_json_roundtrip.cy", source, 42);
}

test "std.json decodes escapes and surrogate pairs" {
    const allocator = std.testing.allocator;
    const input = try bytesLiteral(allocator, "\"a\\u0041\\n\\/\\uD83D\\uDE00\"");
    defer allocator.free(input);
    const expected = try bytesLiteral(allocator, "\"aA\\n/\xF0\x9F\x98\x80\"");
    defer allocator.free(expected);

    const source = try std.fmt.allocPrint(allocator,
        \\import std.json;
        \\
        \\fn owned(raw: []const u8): string!Utf8Error {{
        \\    return string.from(raw);
        \\}}
        \\
        \\fn main(): i32 {{
        \\    var input: [:]u8 = {s};
        \\    var expected: [:]u8 = {s};
        \\    const input_text = owned(input[..]) catch (problem) {{
        \\        const ignored = problem;
        \\        return 30;
        \\    }};
        \\    const expected_text = owned(expected[..]) catch (problem) {{
        \\        const ignored = problem;
        \\        return 31;
        \\    }};
        \\    const value = json.parse(input_text) catch (problem) {{
        \\        return (problem as i32) + 10;
        \\    }};
        \\        const encoded = json.stringify(&value, false);
        \\        if encoded != expected_text {{
        \\            return 1;
        \\        }}
        \\        return 42;
        \\}}
        \\
    , .{ input, expected });
    defer allocator.free(source);

    try helpers.expectNativeSourceExitCode(allocator, "std_json_escapes.cy", source, 42);
}

test "std.json rejects malformed input without leaks" {
    const allocator = std.testing.allocator;
    const bad_leading_zero = try bytesLiteral(allocator, "01");
    defer allocator.free(bad_leading_zero);
    const duplicate_key = try bytesLiteral(allocator, "{\"a\":1,\"\\u0061\":2}");
    defer allocator.free(duplicate_key);
    const trailing_data = try bytesLiteral(allocator, "true false");
    defer allocator.free(trailing_data);
    const lone_surrogate = try bytesLiteral(allocator, "\"\\uD800\"");
    defer allocator.free(lone_surrogate);
    const control_character = try bytesLiteral(allocator, "\"\n\"");
    defer allocator.free(control_character);

    const source = try std.fmt.allocPrint(allocator,
        \\import std.json;
        \\import {{ Error }} from std.json;
        \\
        \\fn owned(raw: []const u8): string!Utf8Error {{
        \\    return string.from(raw);
        \\}}
        \\
        \\fn rejects(raw: []const u8, expected: Error): bool {{
        \\    const text = owned(raw) catch (problem) {{
        \\        const ignored = problem;
        \\        return false;
        \\    }};
        \\    const value = json.parse(text) catch (problem) {{
        \\        return problem == expected;
        \\    }};
        \\        const ignored = value;
        \\        return false;
        \\}}
        \\
        \\fn rejects_bytes(raw: []const u8, expected: Error): bool {{
        \\    const value = json.parse(raw) catch (problem) {{
        \\        return problem == expected;
        \\    }};
        \\    const ignored = value;
        \\    return false;
        \\}}
        \\
        \\fn validate_rejects<T>(raw: T, expected: Error): bool {{
        \\    json.validate(raw) catch (problem) {{
        \\        return problem == expected;
        \\    }};
        \\    return false;
        \\}}
        \\
        \\fn validate_text_rejects(raw: []const u8, expected: Error): bool {{
        \\    const text = owned(raw) catch (problem) {{
        \\        const ignored = problem;
        \\        return false;
        \\    }};
        \\    json.validate(text) catch (problem) {{
        \\        return problem == expected;
        \\    }};
        \\    return false;
        \\}}
        \\
        \\fn main(): i32 {{
        \\    var bad_number: [:]u8 = {s};
        \\    if not rejects(bad_number[..], Error.invalid_token) {{
        \\        return 1;
        \\    }}
        \\    if not validate_text_rejects(bad_number[..], Error.invalid_token) {{
        \\        return 41;
        \\    }}
        \\    var duplicate: [:]u8 = {s};
        \\    if not rejects(duplicate[..], Error.duplicate_key) {{
        \\        return 2;
        \\    }}
        \\    if not validate_text_rejects(duplicate[..], Error.duplicate_key) {{
        \\        return 42;
        \\    }}
        \\    var trailing: [:]u8 = {s};
        \\    if not rejects(trailing[..], Error.trailing_data) {{
        \\        return 3;
        \\    }}
        \\    json.validate("true") catch (problem) {{
        \\        return (problem as i32) + 20;
        \\    }};
        \\    const trailing_text = owned(trailing[..]) catch (problem) {{
        \\        const ignored = problem;
        \\        return 30;
        \\    }};
        \\    if not validate_rejects(trailing_text, Error.trailing_data) {{ return 31; }}
        \\    if not validate_rejects(trailing[..], Error.trailing_data) {{ return 32; }}
        \\    var surrogate: [:]u8 = {s};
        \\    if not rejects(surrogate[..], Error.invalid_unicode) {{
        \\        return 4;
        \\    }}
        \\    if not validate_text_rejects(surrogate[..], Error.invalid_unicode) {{
        \\        return 43;
        \\    }}
        \\    var control: [:]u8 = {s};
        \\    if not rejects(control[..], Error.invalid_escape) {{
        \\        return 5;
        \\    }}
        \\    if not validate_text_rejects(control[..], Error.invalid_escape) {{
        \\        return 44;
        \\    }}
        \\
        \\    var deep: List<u8> = list<u8>();
        \\    var index: usize = 0;
        \\    while index < 258 {{
        \\        deep.push(91);
        \\        index = index + 1;
        \\    }}
        \\    index = 0;
        \\    while index < 258 {{
        \\        deep.push(93);
        \\        index = index + 1;
        \\    }}
        \\    if not rejects(deep[..], Error.depth_exceeded) {{
        \\        return 6;
        \\    }}
        \\    if not validate_text_rejects(deep[..], Error.depth_exceeded) {{
        \\        return 45;
        \\    }}
        \\
        \\    var invalid_utf8: [:]u8 = [34, 255, 34];
        \\    if not rejects_bytes(invalid_utf8[..], Error.invalid_utf8) {{ return 8; }}
        \\    if not validate_rejects(invalid_utf8[..], Error.invalid_utf8) {{ return 46; }}
        \\    return 42;
        \\}}
        \\
    , .{ bad_leading_zero, duplicate_key, trailing_data, lone_surrogate, control_character });
    defer allocator.free(source);

    try helpers.expectNativeSourceExitCode(allocator, "std_json_errors.cy", source, 42);
}

test "std.json pretty output preserves value order" {
    const allocator = std.testing.allocator;
    const input = try bytesLiteral(allocator, "[1,{\"a\":2}]");
    defer allocator.free(input);
    const expected = try bytesLiteral(allocator, "[\n  1,\n  {\n    \"a\": 2\n  }\n]");
    defer allocator.free(expected);

    const source = try std.fmt.allocPrint(allocator,
        \\import std.json;
        \\
        \\fn owned(raw: []const u8): string!Utf8Error {{
        \\    return string.from(raw);
        \\}}
        \\
        \\fn main(): i32 {{
        \\    var input: [:]u8 = {s};
        \\    var expected: [:]u8 = {s};
        \\    const input_text = owned(input[..]) catch (problem) {{
        \\        const ignored = problem;
        \\        return 30;
        \\    }};
        \\    const expected_text = owned(expected[..]) catch (problem) {{
        \\        const ignored = problem;
        \\        return 31;
        \\    }};
        \\    const value = json.parse(input_text) catch (problem) {{
        \\        return (problem as i32) + 10;
        \\    }};
        \\        const pretty = json.stringify(&value);
        \\        if pretty != expected_text {{
        \\            return 1;
        \\        }}
        \\        const compact = json.stringify(&value, false);
        \\        if compact != "[1,{{\"a\":2}}]" {{
        \\            return 2;
        \\        }}
        \\        return 42;
        \\}}
        \\
    , .{ input, expected });
    defer allocator.free(source);

    try helpers.expectNativeSourceExitCode(allocator, "std_json_pretty.cy", source, 42);
}

test "std.json typed accessors read scalars without trapping" {
    const allocator = std.testing.allocator;
    const json_text =
        "{\"ok\":true,\"count\":42,\"ratio\":1.5,\"name\":\"Ada\",\"nothing\":null," ++
        "\"nested\":{\"x\":1},\"items\":[true,7,2.5,\"x\",null]}";
    const input = try bytesLiteral(allocator, json_text);
    defer allocator.free(input);

    const source = try std.fmt.allocPrint(allocator,
        \\import std.json;
        \\
        \\fn owned(raw: []const u8): string!Utf8Error {{
        \\    return string.from(raw);
        \\}}
        \\
        \\fn main(): i32 {{
        \\    var input: [:]u8 = {s};
        \\    const text = owned(input[..]) catch (problem) {{
        \\        const ignored = problem;
        \\        return 30;
        \\    }};
        \\    const value = json.parse(text) catch (problem) {{
        \\        return (problem as i32) + 10;
        \\    }};
        \\    switch value {{
        \\    .object(object) => {{
        \\        if not object.has("ok") {{ return 1; }}
        \\        if object.has("missing") {{ return 2; }}
        \\        if not object.has("nothing") {{ return 3; }}
        \\        if object.bool("ok") is flag {{
        \\            if not flag {{ return 4; }}
        \\        }} else {{
        \\            return 5;
        \\        }}
        \\        if object.bool("count") is ignored {{ return 6; }}
        \\        if object.bool("nothing") is ignored {{ return 7; }}
        \\        if object.bool("missing") is ignored {{ return 8; }}
        \\        if object.int("count") is count {{
        \\            if count != 42 {{ return 9; }}
        \\        }} else {{
        \\            return 10;
        \\        }}
        \\        if object.i64("count") is wide {{
        \\            if wide != 42 {{ return 11; }}
        \\        }} else {{
        \\            return 12;
        \\        }}
        \\        if object.int("ratio") is ignored {{ return 13; }}
        \\        if object.float("ratio") is ratio {{
        \\            if ratio != 1.5 {{ return 14; }}
        \\        }} else {{
        \\            return 15;
        \\        }}
        \\        if object.float("count") is count_float {{
        \\            if count_float != 42.0 {{ return 16; }}
        \\        }} else {{
        \\            return 17;
        \\        }}
        \\        if object.string("name") is name {{
        \\            if name != "Ada" {{ return 18; }}
        \\        }} else {{
        \\            return 19;
        \\        }}
        \\        if object.string("ok") is ignored {{ return 20; }}
        \\        if object.string("nothing") is ignored {{ return 21; }}
        \\        switch object["nested"] {{
        \\        .object(nested) => {{
        \\            if nested.int("x") is x {{
        \\                if x != 1 {{ return 22; }}
        \\            }} else {{
        \\                return 23;
        \\            }}
        \\        }}
        \\        _ => {{
        \\            return 24;
        \\        }}
        \\        }}
        \\        switch object["items"] {{
        \\        .array(items) => {{
        \\            if items.bool(0) is flag {{
        \\                if not flag {{ return 25; }}
        \\            }} else {{
        \\                return 26;
        \\            }}
        \\            if items.int(1) is count {{
        \\                if count != 7 {{ return 27; }}
        \\            }} else {{
        \\                return 28;
        \\            }}
        \\            if items.float(2) is ratio {{
        \\                if ratio != 2.5 {{ return 29; }}
        \\            }} else {{
        \\                return 31;
        \\            }}
        \\            if items.string(3) is text_item {{
        \\                if text_item != "x" {{ return 32; }}
        \\            }} else {{
        \\                return 33;
        \\            }}
        \\            if items.bool(4) is ignored {{ return 34; }}
        \\            if items.int(4) is ignored {{ return 35; }}
        \\            if items.float(4) is ignored {{ return 36; }}
        \\            if items.string(4) is ignored {{ return 37; }}
        \\            if items.bool(5) is ignored {{ return 38; }}
        \\        }}
        \\        _ => {{
        \\            return 39;
        \\        }}
        \\        }}
        \\    }}
        \\    _ => {{
        \\        return 40;
        \\    }}
        \\    }}
        \\    return 42;
        \\}}
        \\
    , .{input});
    defer allocator.free(source);

    try helpers.expectNativeSourceExitCode(allocator, "std_json_accessors.cy", source, 42);
}

test "std.json optional lookup distinguishes null from absence" {
    const source =
        \\import std.json;
        \\fn main(): i32 {
        \\    const value = json.parse("{\"missing\":null,\"zero\":0}") catch (problem) {
        \\        return 1;
        \\    };
        \\    if value.object.contains("absent") {
        \\        return 2;
        \\    }
        \\    if value.object.contains("missing") {
        \\        switch value.object["missing"] {
        \\            .null => {}
        \\            _ => return 3;
        \\        }
        \\    } else {
        \\        return 4;
        \\    }
        \\    if value.object.contains("zero") {
        \\        switch value.object["zero"] {
        \\            .number(number) => {
        \\                if number.spelling != "0" { return 5; }
        \\            }
        \\            _ => return 6;
        \\        }
        \\    } else {
        \\        return 7;
        \\    }
        \\    const items = json.parse("[null,0]") catch (problem) {
        \\        return 8;
        \\    };
        \\    if 2 < items.array.len() {
        \\        return 9;
        \\    }
        \\    if 0 < items.array.len() {
        \\        switch items.array[0] {
        \\            .null => {}
        \\            _ => return 10;
        \\        }
        \\    } else {
        \\        return 11;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_json_optional_lookup.cy",
        source,
        42,
    );
}

test "std.json uses linear-time duplicate indexing and avoids value trees in validation" {
    const source =
        \\import std.json;
        \\import std.time;
        \\import { Error } from std.json;
        \\
        \\extern c("cyna_rt_begin_alloc_counting") fn begin_alloc_counting(): void;
        \\extern c("cyna_rt_total_allocation_count") fn total_allocation_count(): c_llong;
        \\
        \\fn append_decimal(bytes: &List<u8>, value: usize): void {
        \\    const text = value.to_string();
        \\    for byte in text.bytes() {
        \\        bytes.push(byte);
        \\    }
        \\    return;
        \\}
        \\
        \\fn build_object(count: usize, duplicate: bool): string {
        \\    var bytes: List<u8> = list<u8>();
        \\    bytes.push(123);
        \\    var index: usize = 0;
        \\    while index < count {
        \\        if index != 0 {
        \\            bytes.push(44);
        \\        }
        \\        bytes.push(34);
        \\        bytes.push(107);
        \\        bytes.push(101);
        \\        bytes.push(121);
        \\        append_decimal(&bytes, index);
        \\        bytes.push(34);
        \\        bytes.push(58);
        \\        bytes.push(91);
        \\        bytes.push(49);
        \\        bytes.push(44);
        \\        bytes.push(50);
        \\        bytes.push(44);
        \\        bytes.push(51);
        \\        bytes.push(93);
        \\        index = index + 1;
        \\    }
        \\    if duplicate {
        \\        bytes.push(44);
        \\        bytes.push(34);
        \\        bytes.push(107);
        \\        bytes.push(101);
        \\        bytes.push(121);
        \\        bytes.push(48);
        \\        bytes.push(34);
        \\        bytes.push(58);
        \\        bytes.push(91);
        \\        bytes.push(49);
        \\        bytes.push(93);
        \\    }
        \\    bytes.push(125);
        \\    return string.from(bytes.view()) catch (problem) {
        \\        return "";
        \\    };
        \\}
        \\
        \\fn parse_and_time(text: string, count: usize): bool {
        \\    const started = time.Instant.now() catch (problem) {
        \\        return false;
        \\    };
        \\    const value = json.parse(text) catch (problem) {
        \\        return false;
        \\    };
        \\    json.validate(text) catch (problem) {
        \\        return false;
        \\    };
        \\    const finished = time.Instant.now() catch (problem) {
        \\        return false;
        \\    };
        \\    const elapsed = finished.duration_since(started) catch (problem) {
        \\        return false;
        \\    };
        \\    if elapsed.total_nanoseconds() > 5_000_000_000 {
        \\        return false;
        \\    }
        \\    return value.object.len() == count;
        \\}
        \\
        \\fn large_object_check(): bool {
        \\    const count: usize = 16384;
        \\    const text = build_object(count, false);
        \\    if text.len() == 0 {
        \\        return false;
        \\    }
        \\    return parse_and_time(text, count);
        \\}
        \\
        \\fn rejects_parse_duplicate(text: string): bool {
        \\    const value = json.parse(text) catch (problem) {
        \\        return problem == Error.duplicate_key;
        \\    };
        \\    const ignored = value;
        \\    return false;
        \\}
        \\
        \\fn rejects_validate_duplicate(text: string): bool {
        \\    json.validate(text) catch (problem) {
        \\        return problem == Error.duplicate_key;
        \\    };
        \\    return false;
        \\}
        \\
        \\fn allocation_check(): bool {
        \\    begin_alloc_counting();
        \\    const count: usize = 256;
        \\    const text = build_object(count, false);
        \\    const before_parse = total_allocation_count();
        \\    const value = json.parse(text) catch (problem) {
        \\        return false;
        \\    };
        \\    const parse_allocations = total_allocation_count() - before_parse;
        \\    const before_validate = total_allocation_count();
        \\    json.validate(text) catch (problem) {
        \\        return false;
        \\    };
        \\    const validate_allocations = total_allocation_count() - before_validate;
        \\    if value.object.len() != count {
        \\        return false;
        \\    }
        \\    if validate_allocations >= parse_allocations {
        \\        return false;
        \\    }
        \\    const duplicate = build_object(count, true);
        \\    if not rejects_parse_duplicate(duplicate) or
        \\       not rejects_validate_duplicate(duplicate) {
        \\        return false;
        \\    }
        \\    return true;
        \\}
        \\
        \\fn main(): i32 {
        \\    if not large_object_check() {
        \\        return 1;
        \\    }
        \\    if not allocation_check() {
        \\        return 2;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_json_hot_paths.cy",
        source,
        42,
    );
}
