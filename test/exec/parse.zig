const std = @import("std");
const helpers = @import("../helpers.zig");

test "std.parse and FromString cover builtin and user types" {
    const source =
        \\import std.parse;
        \\
        \\enum UserParseError {
        \\    invalid = 0,
        \\}
        \\
        \\struct UserNumber {
        \\    value: u64;
        \\}
        \\
        \\impl UserNumber: FromString {
        \\    type Error = UserParseError;
        \\
        \\    fn from_string(text: string): UserNumber ! UserParseError {
        \\        if text == "answer" {
        \\            return UserNumber { value: 42 };
        \\        }
        \\        throw UserParseError.invalid;
        \\    }
        \\}
        \\
        \\fn main(): i32 {
        \\    const parsed = parse.parse<u64>("42") catch (problem) {
        \\        return 1;
        \\    };
        \\    if parsed != 42 { return 2; }
        \\
        \\    const direct = u64.from_string("+7") catch (problem) {
        \\        return 3;
        \\    };
        \\    if direct != 7 { return 4; }
        \\
        \\    const qualified = u64::FromString.from_string("9") catch (problem) {
        \\        return 5;
        \\    };
        \\    if qualified != 9 { return 6; }
        \\
        \\    const negative = i64.from_string("-9223372036854775808") catch (problem) {
        \\        return 7;
        \\    };
        \\    if negative != (-9223372036854775807 - 1) { return 8; }
        \\
        \\    const ignored_empty = u64.from_string("") catch (problem) {
        \\        if problem != ParseError.invalid { return 9; }
        \\        yield 0;
        \\    };
        \\    const ignored_overflow = u8.from_string("256") catch (problem) {
        \\        if problem != ParseError.overflow { return 10; }
        \\        yield 0;
        \\    };
        \\    const ignored_signed_overflow = i8.from_string("-129") catch (problem) {
        \\        if problem != ParseError.overflow { return 11; }
        \\        yield 0;
        \\    };
        \\
        \\    const user = parse.parse<UserNumber>("answer") catch (problem) {
        \\        if problem != UserParseError.invalid { return 12; }
        \\        return 13;
        \\    };
        \\    return (user.value as i32) - 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_parse_from_string.cy",
        source,
        0,
    );
}

test "FromString covers bool, string, char, and float types" {
    const body =
        \\import std.parse;
        \\
        \\fn main(): i32 {
        \\    const yes = parse.parse<bool>("true") catch (problem) { return 1; };
        \\    if not yes { return 2; }
        \\    const affirm = parse.parse<bool>("yes") catch (problem) { return 3; };
        \\    if not affirm { return 4; }
        \\    const enabled = parse.parse<bool>("on") catch (problem) { return 5; };
        \\    if not enabled { return 6; }
        \\    const one = parse.parse<bool>("1") catch (problem) { return 7; };
        \\    if not one { return 8; }
        \\    const no = parse.parse<bool>("no") catch (problem) { return 9; };
        \\    if no { return 10; }
        \\    const off = parse.parse<bool>("off") catch (problem) { return 11; };
        \\    if off { return 12; }
        \\    const zero = parse.parse<bool>("0") catch (problem) { return 13; };
        \\    if zero { return 14; }
        \\    const false_text = parse.parse<bool>("false") catch (problem) { return 15; };
        \\    if false_text { return 16; }
        \\    const bad_bool = parse.parse<bool>("ON") catch (problem) {
        \\        if problem != ParseError.invalid { return 17; }
        \\        yield false;
        \\    };
        \\    const rejected_bool = parse.parse<bool>("maybe") catch (problem) {
        \\        if problem != ParseError.invalid { return 18; }
        \\        yield false;
        \\    };
        \\    const empty_bool = parse.parse<bool>("") catch (problem) {
        \\        if problem != ParseError.invalid { return 19; }
        \\        yield false;
        \\    };
        \\
        \\    const text = parse.parse<string>("hello") catch (problem) { return 20; };
        \\    if text != "hello" { return 21; }
        \\    const empty_text = parse.parse<string>("") catch (problem) { return 22; };
        \\    if empty_text.len() != 0 { return 23; }
        \\
        \\    const letter = parse.parse<char>("a") catch (problem) { return 24; };
        \\    if letter != 'a' { return 25; }
        \\    const accent = parse.parse<char>("é") catch (problem) { return 26; };
        \\    if accent != '\u{00e9}' { return 27; }
        \\    const face = parse.parse<char>("🙂") catch (problem) { return 28; };
        \\    if face != '\u{1f642}' { return 29; }
        \\    const bad_char = parse.parse<char>("ab") catch (problem) {
        \\        if problem != ParseError.invalid { return 30; }
        \\        yield 'a';
        \\    };
        \\    const empty_char = parse.parse<char>("") catch (problem) {
        \\        if problem != ParseError.invalid { return 31; }
        \\        yield 'a';
        \\    };
        \\
        \\    const half = parse.parse<f64>("1.5") catch (problem) { return 35; };
        \\    if half != 1.5 { return 36; }
        \\    const scaled = parse.parse<f64>("1e3") catch (problem) { return 37; };
        \\    if scaled != 1000.0 { return 38; }
        \\    const leading = parse.parse<f64>(".5") catch (problem) { return 39; };
        \\    if leading != 0.5 { return 40; }
        \\    const signed = parse.parse<f64>("+.5") catch (problem) { return 41; };
        \\    if signed != 0.5 { return 42; }
        \\    const negative = parse.parse<f64>("-0.00123") catch (problem) { return 43; };
        \\    if negative != -0.00123 { return 44; }
        \\    const tenth = parse.parse<f64>("0.1") catch (problem) { return 45; };
        \\    const tenth_ref: f64 = 0.1;
        \\    if tenth != tenth_ref { return 46; }
        \\    const overflow = parse.parse<f64>("1e400") catch (problem) {
        \\        if problem != ParseError.overflow { return 47; }
        \\        yield 0.0;
        \\    };
        \\    const malformed = parse.parse<f64>("abc") catch (problem) {
        \\        if problem != ParseError.invalid { return 48; }
        \\        yield 0.0;
        \\    };
        \\    const double_point = parse.parse<f64>("1.2.3") catch (problem) {
        \\        if problem != ParseError.invalid { return 49; }
        \\        yield 0.0;
        \\    };
        \\    const hex_float = parse.parse<f64>("0x10") catch (problem) {
        \\        if problem != ParseError.invalid { return 50; }
        \\        yield 0.0;
        \\    };
        \\    const trailing_space = parse.parse<f64>("1.5 ") catch (problem) {
        \\        if problem != ParseError.invalid { return 51; }
        \\        yield 0.0;
        \\    };
        \\    const empty_float = parse.parse<f64>("") catch (problem) {
        \\        if problem != ParseError.invalid { return 52; }
        \\        yield 0.0;
        \\    };
        \\    const single_f32 = parse.parse<f32>("2.5") catch (problem) { return 53; };
        \\    if single_f32 != 2.5 { return 54; }
        \\    const f32_overflow = parse.parse<f32>("3.5e38") catch (problem) {
        \\        if problem != ParseError.overflow { return 55; }
        \\        yield 0.0;
        \\    };
        \\
        \\    const value: f64 = 0.1;
        \\    const round_trip = parse.parse<f64>(value.to_string()) catch (problem) { return 56; };
        \\    if round_trip != value { return 57; }
        \\    const flag_value: bool = true;
        \\    const flag_text = flag_value.to_string();
        \\    const flag_round = parse.parse<bool>(flag_text) catch (problem) { return 58; };
        \\    if not flag_round { return 59; }
        \\    return 0;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_parse_extended_from_string.cy",
        body,
        0,
    );
}

test "ToString converts builtin and user values" {
    const source =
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
        \\    const number: i32 = -42;
        \\    const number_text = number.to_string();
        \\    if number_text != "-42" { return 1; }
        \\
        \\    const flag = true;
        \\    if flag.to_string() != "true" { return 2; }
        \\
        \\    const user = User { name: "Chao" };
        \\    if user.to_string() != "Chao" { return 3; }
        \\
        \\    const ratio: f64 = 1.25;
        \\    if ratio.to_string() != "1.250000" { return 4; }
        \\
        \\    const rendered = $"user={user}";
        \\    if rendered != "user=Chao" { return 5; }
        \\
        \\    const letter: char = 'A';
        \\    if letter.to_string() != "A" { return 6; }
        \\    const euro: char = '\u{20ac}';
        \\    if euro.to_string().bytes().len() != 3 { return 7; }
        \\    if $"letter={letter}" != "letter=A" { return 8; }
        \\    return 0;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_to_string.cy",
        source,
        0,
    );
}
