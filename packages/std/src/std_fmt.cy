pub enum FormatError: i32 {
    buffer_too_small = 0,
}

pub fn bytes_into(dest: []u8, value: []const u8): usize ! FormatError {
    if value.len() > dest.len() {
        throw FormatError.buffer_too_small;
    }
    var index: usize = 0;
    while index < value.len() {
        dest[index] = value[index];
        index = index + 1;
    }
    return value.len();
}

pub fn bool_into(dest: []u8, value: bool): usize ! FormatError {
    if value {
        return bytes_into(dest, "true".bytes());
    }
    return bytes_into(dest, "false".bytes());
}

pub fn u64_into(dest: []u8, value: u64): usize ! FormatError {
    var remaining = value;
    var digits: usize = 1;
    while remaining >= 10 {
        remaining = remaining / 10;
        digits = digits + 1;
    }
    if digits > dest.len() {
        throw FormatError.buffer_too_small;
    }
    remaining = value;
    var position = digits;
    while position > 0 {
        position = position - 1;
        dest[position] = ((remaining % 10) as u8) + (48 as u8);
        remaining = remaining / 10;
    }
    return digits;
}

pub fn i64_into(dest: []u8, value: i64): usize ! FormatError {
    if value >= 0 {
        return u64_into(dest, value as u64);
    }
    if dest.len() == 0 {
        throw FormatError.buffer_too_small;
    }
    const magnitude = ((-(value + 1)) as u64) + 1;
    // Check capacity before writing the sign so failure leaves dest untouched.
    var remaining = magnitude;
    var digits: usize = 1;
    while remaining >= 10 {
        remaining = remaining / 10;
        digits = digits + 1;
    }
    if digits + 1 > dest.len() {
        throw FormatError.buffer_too_small;
    }
    const written = try u64_into(dest[1..], magnitude);
    dest[0] = 45;
    return written + 1;
}
