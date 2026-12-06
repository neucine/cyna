//! Endian-aware integer encoding and decoding for byte sequences.

pub enum BinaryError: i32 {
    truncated = 0,
}

pub fn u16_from_be(bytes: []const u8): u16 ! BinaryError {
    if bytes.len() < 2 {
        throw BinaryError.truncated;
    }
    return ((bytes[0] as u16) << 8) | (bytes[1] as u16);
}

pub fn u16_from_le(bytes: []const u8): u16 ! BinaryError {
    if bytes.len() < 2 {
        throw BinaryError.truncated;
    }
    return ((bytes[1] as u16) << 8) | (bytes[0] as u16);
}

pub fn u16_to_be(value: u16): [2]u8 {
    return [((value >> 8) & 0xff) as u8, (value & 0xff) as u8];
}

pub fn u16_to_le(value: u16): [2]u8 {
    return [(value & 0xff) as u8, ((value >> 8) & 0xff) as u8];
}

pub fn u32_from_be(bytes: []const u8): u32 ! BinaryError {
    if bytes.len() < 4 {
        throw BinaryError.truncated;
    }
    return ((bytes[0] as u32) << 24) |
    ((bytes[1] as u32) << 16) |
    ((bytes[2] as u32) << 8) |
    (bytes[3] as u32);
}

pub fn u32_from_le(bytes: []const u8): u32 ! BinaryError {
    if bytes.len() < 4 {
        throw BinaryError.truncated;
    }
    return ((bytes[3] as u32) << 24) |
    ((bytes[2] as u32) << 16) |
    ((bytes[1] as u32) << 8) |
    (bytes[0] as u32);
}

pub fn u32_to_be(value: u32): [4]u8 {
    return [((value >> 24) & 0xff) as u8, ((value >> 16) & 0xff) as u8, ((value >> 8) & 0xff) as u8, (value & 0xff) as u8];
}

pub fn u32_to_le(value: u32): [4]u8 {
    return [(value & 0xff) as u8, ((value >> 8) & 0xff) as u8, ((value >> 16) & 0xff) as u8, ((value >> 24) & 0xff) as u8];
}
