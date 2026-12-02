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
