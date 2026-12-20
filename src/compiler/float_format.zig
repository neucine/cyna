const std = @import("std");

pub const Format = enum {
    ieee,
    bfloat,

    pub fn encode16(format: Format, value: f64) u16 {
        if (format == .ieee) return @bitCast(@as(f16, @floatCast(value)));
        const sign: u16 = if (std.math.signbit(value)) 0x8000 else 0;
        if (std.math.isNan(value)) return sign | 0x7fc0;
        const magnitude = @abs(value);
        if (magnitude >= 0x1p128) return sign | 0x7f80;
        const exponent: u16 = @intCast(@as(u64, @bitCast(magnitude)) >> 52);
        const biased = @max(1, exponent -| 896);
        const scale: f64 = @bitCast(@as(u64, biased + 889) << 52);
        const units = magnitude / scale;
        const whole: u16 = @intFromFloat(units);
        const fraction = units - @as(f64, @floatFromInt(whole));
        const increment: u16 = @intFromBool(fraction > 0.5 or (fraction == 0.5 and whole & 1 != 0));
        return sign | (((biased - 1) << 7) + whole + increment);
    }

    pub fn round16(format: Format, value: f64) f64 {
        const bits = format.encode16(value);
        return if (format == .ieee) @as(f16, @bitCast(bits)) else @as(f32, @bitCast(@as(u32, bits) << 16));
    }
};
