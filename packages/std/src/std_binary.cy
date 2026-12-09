//! Endian-aware integer encoding and decoding for byte sequences.

pub enum BinaryError: i32 {
    truncated = 0,
}
pub union BinaryInteger = u16 | u32;

pub fn from_be<T: BinaryInteger>(bytes: []const u8): T ! BinaryError {
    if (T == u16) {
        if bytes.len() < 2 {
            throw BinaryError.truncated;
        }
        return ((bytes[0] as u16) << 8) | (bytes[1] as u16);
    } else {
        if bytes.len() < 4 {
            throw BinaryError.truncated;
        }
        return ((bytes[0] as u32) << 24) | ((bytes[1] as u32) << 16) |
        ((bytes[2] as u32) << 8) | (bytes[3] as u32);
    }
}

pub fn from_le<T: BinaryInteger>(bytes: []const u8): T ! BinaryError {
    if (T == u16) {
        if bytes.len() < 2 {
            throw BinaryError.truncated;
        }
        return ((bytes[1] as u16) << 8) | (bytes[0] as u16);
    } else {
        if bytes.len() < 4 {
            throw BinaryError.truncated;
        }
        return ((bytes[3] as u32) << 24) | ((bytes[2] as u32) << 16) |
        ((bytes[1] as u32) << 8) | (bytes[0] as u32);
    }
}

pub fn to_be<T: BinaryInteger, const N: usize>(value: T): [N]u8 ! BinaryError {
    var dest: [N]u8 = [0] ** N;
    if (T == u16) {
        if N != 2 {
            throw BinaryError.truncated;
        }
        dest[0] = ((value >> 8) & 0xff) as u8;
        dest[1] = (value & 0xff) as u8;
    } else {
        if N != 4 {
            throw BinaryError.truncated;
        }
        dest[0] = ((value >> 24) & 0xff) as u8;
        dest[1] = ((value >> 16) & 0xff) as u8;
        dest[2] = ((value >> 8) & 0xff) as u8;
        dest[3] = (value & 0xff) as u8;
    }
    return dest;
}

pub fn to_le<T: BinaryInteger, const N: usize>(value: T): [N]u8 ! BinaryError {
    var dest: [N]u8 = [0] ** N;
    if (T == u16) {
        if N != 2 {
            throw BinaryError.truncated;
        }
        dest[0] = (value & 0xff) as u8;
        dest[1] = ((value >> 8) & 0xff) as u8;
    } else {
        if N != 4 {
            throw BinaryError.truncated;
        }
        dest[0] = (value & 0xff) as u8;
        dest[1] = ((value >> 8) & 0xff) as u8;
        dest[2] = ((value >> 16) & 0xff) as u8;
        dest[3] = ((value >> 24) & 0xff) as u8;
    }
    return dest;
}
