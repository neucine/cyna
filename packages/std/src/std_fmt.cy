//! Formatting helpers for writing values into byte buffers.

pub enum FormatError: i32 {
    buffer_too_small = 0,
}

@intrinsic("interpolate_into")
fn interpolate_into(dest: []u8, text: string): usize ! FormatError;

type ByteSlice = []const u8;
pub union Formattable = ByteSlice | bool | u64 | i64 | string;

pub enum Alignment {
    left = 0,
    right,
    center,
}

pub enum Style {
    decimal = 0,
    lower_hex,
    upper_hex,
    binary,
    octal,
}

pub struct FormatSpec {
    pub width: usize = 0;
    pub alignment: ?Alignment = none;
    pub style: Style = .decimal;
}

/// Writes a value into `dest`. An interpolated string uses the same format
/// grammar as `print` and is written directly into `dest` without creating an
/// intermediate `string`. Returns the number of bytes written.
pub fn format<T: Formattable>(dest: []u8, value: T, spec: ?FormatSpec = none): usize ! FormatError {
    var options = FormatSpec {};
    if spec is configured {
        options = configured;
    }
    if (T == bool) {
        var text: []const u8 = "false".bytes();
        if value {
            text = "true".bytes();
        }
        var alignment = Alignment.left;
        if options.alignment is configured {
            alignment = configured;
        }
        return write_padded(dest, text, options.width, alignment);
    } else if (T == u64) {
        return write_integer(dest, value as u64, false, options);
    } else if (T == i64) {
        if options.style == Style.decimal {
            return write_signed(dest, value);
        }
        return write_integer(dest, value as~ u64, false, options);
    } else if T == (ByteSlice) {
        var alignment = Alignment.left;
        if options.alignment is configured {
            alignment = configured;
        }
        return write_padded(dest, value, options.width, alignment);
    } else if (T == string) {
        var alignment = Alignment.left;
        if options.alignment is configured {
            alignment = configured;
        }
        return write_padded(dest, value.bytes(), options.width, alignment);
    } else {
        compile_error("unsupported std.fmt type");
    }
}

fn continuation_byte(value: u8): bool {
    return (value & 0xc0) == 0x80;
}

fn scalar_count(value: []const u8): usize {
    var count: usize = 0;
    var index: usize = 0;
    while index < value.len() {
        if not continuation_byte(value[index]) {
            count = count + 1;
        }
        index = index + 1;
    }
    return count;
}

fn write_padded(
    dest: []u8,
    value: []const u8,
    width: usize,
    alignment: Alignment
): usize ! FormatError {
    var padding: usize = 0;
    if width != 0 {
        const content_width = scalar_count(value);
        if width > content_width {
            padding = width - content_width;
        }
    }
    var left_padding = 0;
    var right_padding = padding;
    if alignment == Alignment.right {
        left_padding = padding;
        right_padding = 0;
    } else if alignment == Alignment.center {
        left_padding = padding / 2;
        right_padding = padding - left_padding;
    }
    if left_padding + value.len() + right_padding > dest.len() {
        throw FormatError.buffer_too_small;
    }
    var index: usize = 0;
    while index < left_padding {
        dest[index] = 32;
        index = index + 1;
    }
    var value_index: usize = 0;
    while value_index < value.len() {
        dest[index] = value[value_index];
        index = index + 1;
        value_index = value_index + 1;
    }
    while right_padding > 0 {
        dest[index] = 32;
        index = index + 1;
        right_padding = right_padding - 1;
    }
    return index;
}

fn write_unsigned(buf: []u8, value: u64, base: u64, upper: bool, negative: bool): usize {
    var remaining = value;
    var reverse: [64]u8 = [];
    var count: usize = 0;
    while remaining >= base {
        const digit = (remaining % base) as u8;
        var encoded = digit + 87;
        if digit < 10 {
            encoded = digit + 48;
        } else if upper {
            encoded = digit + 55;
        }
        reverse[count] = encoded;
        remaining = remaining / base;
        count = count + 1;
    }
    const digit = remaining as u8;
    var encoded = digit + 87;
    if digit < 10 {
        encoded = digit + 48;
    } else if upper {
        encoded = digit + 55;
    }
    reverse[count] = encoded;
    count = count + 1;
    var position: usize = 0;
    if negative {
        buf[0] = 45;
        position = 1;
    }
    while count > 0 {
        count = count - 1;
        buf[position] = reverse[count];
        position = position + 1;
    }
    return position;
}

fn write_integer(dest: []u8, value: u64, negative: bool, spec: FormatSpec): usize ! FormatError {
    const base: u64 = switch (spec.style) {
        .decimal => 10;
        .lower_hex => 16;
        .upper_hex => 16;
        .binary => 2;
        .octal => 8;
    };
    var scratch: [64]u8 = [];
    const count = write_unsigned(scratch[..], value, base, spec.style == .upper_hex, negative);
    const text: []const u8 = scratch[0..count];
    var alignment = Alignment.right;
    if spec.alignment is configured {
        alignment = configured;
    }
    return write_padded(dest, text, spec.width, alignment);
}

fn write_signed(dest: []u8, value: i64): usize ! FormatError {
    var magnitude: u64 = 0;
    var negative = false;
    if value < 0 {
        const plus_one = value + 1;
        const positive = -(plus_one);
        const casted = positive as u64;
        magnitude = casted + 1;
        negative = true;
    } else {
        magnitude = value as u64;
    }
    return write_integer(dest, magnitude, negative, FormatSpec {});
}
