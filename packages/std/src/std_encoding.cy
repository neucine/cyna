//! UTF-8 validation and hexadecimal encoding helpers.

// Locate the first malformed UTF-8 sequence without changing the input.
pub extern c fn utf8_first_error(bytes: []const u8): ?Utf8Issue;

pub enum HexError {
    odd_length = 0;
    invalid_digit;
}

fn lower_hex_digit(value: u8): u8 {
    if value < 10 {
        return 48 + value;
    }
    return 87 + value;
}

fn is_hex_digit(byte: u8): bool {
    return (byte >= 48 and byte <= 57) or
    (byte >= 65 and byte <= 70) or
    (byte >= 97 and byte <= 102);
}

fn hex_digit_value(byte: u8): u8 {
    if byte <= 57 {
        return byte - 48;
    }
    if byte <= 70 {
        return byte - 55;
    }
    return byte - 87;
}

// The UTF-8 constructor cannot fail because this function emits ASCII only.
pub fn hex_encode(bytes: []const u8): string {
    var encoded = list<u8>();
    var index: usize = 0;
    while index < bytes.len() {
        const byte = bytes[index];
        encoded.push(lower_hex_digit(byte >> 4));
        encoded.push(lower_hex_digit(byte & 15));
        index = index + 1;
    }
    return string.from(encoded.view()) catch (problem) {
        const ignored = problem;
        panic("hex_encode produced invalid UTF-8");
    };
}

pub fn encode_hex(bytes: []const u8): string {
    return hex_encode(bytes);
}

pub fn hex_decode(text: string): List<u8> !HexError {
    const bytes = text.bytes();
    if bytes.len() % 2 != 0 {
        throw HexError.odd_length;
    }

    var index: usize = 0;
    while index < bytes.len() {
        if not is_hex_digit(bytes[index]) {
            throw HexError.invalid_digit;
        }
        index = index + 1;
    }

    var decoded = list<u8>();
    decoded.reserve(bytes.len() / 2);
    index = 0;
    while index < bytes.len() {
        const high = hex_digit_value(bytes[index]);
        const low = hex_digit_value(bytes[index + 1]);
        decoded.push((high << 4) | low);
        index = index + 2;
    }
    return decoded;
}

pub fn decode_hex(text: string): List<u8> !HexError {
    return try hex_decode(text);
}
