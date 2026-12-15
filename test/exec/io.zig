const std = @import("std");

const helpers = @import("../helpers.zig");

test "generic bounded formatting writes into caller storage" {
    const source =
        \\import std.fmt;
        \\
        \\fn main(): i32 {
        \\    var buffer: [24]u8 = [];
        \\    const max: u64 = 18446744073709551615;
        \\    const count = fmt.format(buffer[..], max) catch (code) { return 1; };
        \\    if count != 20 or buffer[0] != 49 or buffer[19] != 53 { return 2; }
        \\    const min: i64 = -9223372036854775807 - 1;
        \\    const signed_count = fmt.format(buffer[..], min) catch (code) { return 3; };
        \\    if signed_count != 20 or buffer[0] != 45 or buffer[19] != 56 { return 4; }
        \\    var tiny: [1]u8 = [99];
        \\    const failure = fmt.format(tiny[..], 42 as u64) catch (code) => 0;
        \\    if failure != 0 or tiny[0] != 99 { return 5; }
        \\    const truth = fmt.format(buffer[..], true) catch (code) { return 6; };
        \\    if truth != 4 or buffer[0] != 116 { return 7; }
        \\    const bytes = fmt.format(buffer[..], "abc".bytes()) catch (code) { return 8; };
        \\    if bytes != 3 or buffer[0] != 97 or buffer[2] != 99 { return 9; }
        \\    return 42;
        \\}
    ;
    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "bounded_fmt", "native_bounded_fmt.cy", source, 42);
}

test "fixed-buffer formatting shares width alignment and integer bases" {
    const source =
        \\import std.fmt;
        \\import { Alignment, FormatSpec, Style } from std.fmt;
        \\
        \\fn main(): i32 {
        \\    var buffer: [24]u8 = [];
        \\    const integer_spec = FormatSpec {
        \\        width: 5,
        \\        alignment: Alignment.right,
        \\        style: Style.lower_hex
        \\    };
        \\    const count = fmt.format(buffer[..], 42 as u64, integer_spec) catch (problem) {
        \\        return 1;
        \\    };
        \\    if count != 5 or buffer[0] != 32 or buffer[3] != 50 or buffer[4] != 97 { return 2; }
        \\
        \\    const centered = FormatSpec {
        \\        width: 6,
        \\        alignment: Alignment.center
        \\    };
        \\    const truth_count = fmt.format(buffer[..], true, centered) catch (problem) {
        \\        return 3;
        \\    };
        \\    if truth_count != 6 or buffer[0] != 32 or buffer[1] != 116 or buffer[5] != 32 { return 4; }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "bounded_fmt_layout", "native_bounded_fmt_layout.cy", source, 42);
}

test "zero width formatting preserves multibyte text without padding" {
    const source =
        \\import std.fmt;
        \\import { Alignment, FormatSpec } from std.fmt;
        \\
        \\fn main(): i32 {
        \\    var buffer: [8]u8 = [];
        \\    const text = "é名";
        \\    const bytes = text.bytes();
        \\
        \\    const default_count = fmt.format(buffer[..], bytes) catch (problem) {
        \\        return 1;
        \\    };
        \\    if default_count != 5 or
        \\       buffer[0] != 195 or buffer[1] != 169 or
        \\       buffer[2] != 229 or buffer[3] != 144 or buffer[4] != 141 {
        \\        return 2;
        \\    }
        \\
        \\    const zero_count = fmt.format(buffer[..], bytes, FormatSpec {
        \\        width: 0,
        \\        alignment: Alignment.right
        \\    }) catch (problem) {
        \\        return 3;
        \\    };
        \\    if zero_count != 5 or buffer[0] != 195 or buffer[4] != 141 {
        \\        return 4;
        \\    }
        \\
        \\    var padded: [8]u8 = [];
        \\    const padded_count = fmt.format(padded[..], bytes, FormatSpec {
        \\        width: 4,
        \\        alignment: Alignment.right
        \\    }) catch (problem) {
        \\        return 5;
        \\    };
        \\    if padded_count != 7 or
        \\       padded[0] != 32 or padded[1] != 32 or
        \\       padded[2] != 195 or padded[6] != 141 {
        \\        return 6;
        \\    }
        \\
        \\    var tiny: [4]u8 = [9, 8, 7, 6];
        \\    const failed = fmt.format(tiny[..], bytes, FormatSpec {
        \\        width: 0,
        \\        alignment: Alignment.center
        \\    }) catch (problem) => 0;
        \\    if failed != 0 or tiny[0] != 9 or tiny[3] != 6 {
        \\        return 7;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(
        std.testing.allocator,
        "bounded_fmt_zero_width_unicode",
        "native_bounded_fmt_zero_width_unicode.cy",
        source,
        42,
    );
}

test "interpolated formatting writes through caller storage" {
    const source =
        \\import std.fmt;
        \\
        \\fn main(): i32 {
        \\    var buffer: [64]u8 = [];
        \\    const name = "cyna";
        \\    const ok = true;
        \\    const ratio: f64 = 1.5;
        \\    const count = fmt.format(buffer[..], $"{name:>5} {ok} {ratio:.2f}") catch (problem) {
        \\        return 1;
        \\    };
        \\    if count != 15 { return 2; }
        \\    if buffer[0] != 32 or buffer[1] != 99 or buffer[5] != 32 { return 3; }
        \\    if buffer[6] != 116 or buffer[14] != 48 { return 4; }
        \\    var tiny: [2]u8 = [99, 98];
        \\    const failed = fmt.format(tiny[..], $"abc") catch (problem) => 0;
        \\    if failed != 0 or tiny[0] != 99 or tiny[1] != 98 { return 5; }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "bounded_fmt_interpolated", "native_bounded_fmt_interpolated.cy", source, 42);
}

test "interpolated formatting supports spec fallback and ToString values" {
    const source =
        \\import std.fmt;
        \\import { Alignment, FormatSpec } from std.fmt;
        \\
        \\struct User {
        \\    name: string;
        \\}
        \\
        \\impl User: ToString {
        \\    fn to_string(self: &const User): string {
        \\        return self.name.clone();
        \\    }
        \\}
        \\
        \\fn main(): i32 {
        \\    var buffer: [32]u8 = [];
        \\    const name = "cyna";
        \\    const fallback_spec = FormatSpec {
        \\        width: 6,
        \\        alignment: Alignment.right
        \\    };
        \\    const fallback = fmt.format(buffer[..], $"{name}", fallback_spec) catch (problem) {
        \\        return 1;
        \\    };
        \\    if fallback != 6 { return 2; }
        \\    if buffer[0] != 32 or buffer[1] != 32 or buffer[2] != 99 or buffer[5] != 97 { return 3; }
        \\
        \\    const user = User { name: "Chao" };
        \\    const direct = fmt.format(buffer[..], $"[{user:>6}]") catch (problem) {
        \\        return 4;
        \\    };
        \\    if direct != 8 { return 5; }
        \\    if buffer[0] != 91 or buffer[1] != 32 or buffer[2] != 32 or buffer[3] != 67 or buffer[7] != 93 { return 6; }
        \\
        \\    var tiny: [3]u8 = [99, 98, 99];
        \\    const number = 42;
        \\    const too_small = fmt.format(tiny[..], $"ab{number}") catch (problem) => 0;
        \\    if too_small != 0 or tiny[0] != 99 or tiny[1] != 98 or tiny[2] != 99 { return 7; }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "bounded_fmt_interpolated_fallback", "native_bounded_fmt_interpolated_fallback.cy", source, 42);
}

test "generic formatter rejects unsupported types at the call site" {
    const source =
        \\import std.fmt;
        \\
        \\fn main(): i32 {
        \\    var buffer: [8]u8 = [];
        \\    const value: u32 = 42;
        \\    const count = fmt.format(buffer[..], value) catch (code) => 0;
        \\    return count as i32;
        \\}
    ;
    try helpers.expectLoadedSemanticFailedMessage(
        std.testing.allocator,
        "unsupported_fmt_type",
        source,
        "is not an alternative of closed generic set",
    );
}

test "print and println support string bool and integer values" {
    const source =
        \\fn main(): i32 {
        \\    print("hello");
        \\    println(true);
        \\    println(42);
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "print_basic_values", "native_print_basic_values.cy", source, 42);
}

test "panic is available from the bundled prelude" {
    const link_source =
        \\fn main(): i32 {
        \\    if false {
        \\        panic("unreachable");
        \\    }
        \\    return 0;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "panic_prelude_native_link", "native_panic_prelude_link.cy", link_source, 0);

    const panic_source =
        \\fn main(): i32 {
        \\    panic("boom");
        \\    return 0;
        \\}
    ;

    var scratch = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer scratch.deinit();
    const outcome = try helpers.test_exec.runNativeSourceOutcome(scratch.allocator(), "native_panic_prelude_failure.cy", panic_source);
    try std.testing.expectEqual(helpers.test_exec.NativeRunOutcome{ .exited = 101 }, outcome);
}

test "terminal panic and false assertion end non-void paths" {
    var scratch = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer scratch.deinit();
    const allocator = scratch.allocator();
    const panic_outcome = try helpers.test_exec.runNativeSourceOutcome(allocator, "native_terminal_panic.cy",
        \\fn fail(): i32 { panic("stopped"); }
        \\fn main(): i32 { return fail(); }
    );
    try std.testing.expectEqual(helpers.test_exec.NativeRunOutcome{ .exited = 101 }, panic_outcome);
    try helpers.expectNativeNamedSourceExitCode(allocator, "conditional_terminal_panic", "native_conditional_terminal_panic.cy",
        \\fn choose(stop: bool): i32 {
        \\    if stop { panic("stopped"); } else { return 42; }
        \\}
        \\fn main(): i32 { return choose(false); }
    , 42);
    try helpers.test_exec.expectNativeSourceFailureMessage(allocator, "native_terminal_assert.cy",
        \\fn fail(): i32 { assert(false); }
        \\fn main(): i32 { return fail(); }
    , "cyna assertion failed");
}

test "println accepts named unsigned integers" {
    const source =
        \\fn main(): i32 {
        \\    const value: u8 = 42;
        \\    println(value);
        \\    return 0;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "println_named_unsigned_int", "native_print_named_unsigned_int.cy", source, 0);
}

test "interpolated strings support projection bool and integer formats" {
    const source =
        \\struct User {
        \\    pub name: string;
        \\    pub id: i32;
        \\}
        \\
        \\fn main(): i32 {
        \\    const user = User { name: "ada", id: 26 };
        \\    const ok = true;
        \\    const msg = $"name={user.name} id={user.id:x}/{user.id:X}/{user.id:b}/{user.id:o} ok={ok} braces=\{\}";
        \\    if msg == "name=ada id=1a/1A/11010/32 ok=true braces={}" {
        \\        return 42;
        \\    }
        \\    return 0;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "interpolated_string_projection_formats", "native_interpolated_string_projection_formats.cy", source, 42);
}

test "interpolation supports width alignment and fixed float precision" {
    const source =
        \\fn main(): i32 {
        \\    const name = "Ada";
        \\    const count: u32 = 42;
        \\    const ratio: f64 = 1.25;
        \\    const unicode = "名字";
        \\    const msg = $"[{name:<5}][{name:>5}][{name:^6}][{count:>5}][{count:4x}][{ratio:.2f}][{ratio:8.2f}][{unicode:4}]";
        \\    if msg != "[Ada  ][  Ada][ Ada  ][   42][  2a][1.25][    1.25][名字  ]" {
        \\        return 0;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "interpolated_string_layout_formats", "native_interpolated_string_layout_formats.cy", source, 42);
}

test "numeric plus still works after string plus rejection" {
    const source =
        \\fn main(): i32 {
        \\    if 40 + 2 == 42 {
        \\        return 42;
        \\    }
        \\    return 0;
        \\}
    ;

    try helpers.expectNativeNamedSourceExitCode(std.testing.allocator, "numeric_plus_still_works", "native_numeric_plus_still_works.cy", source, 42);
}
