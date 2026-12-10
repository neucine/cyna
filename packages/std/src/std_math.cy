//! Hosted scalar math functions for f32 and f64 values.

pub union FloatValue = f32 | f64;
// The C shims exchange IEEE bit patterns so NaN and infinity pass through the
// C boundary without a checked float-to-float cast.
extern c("cyna_std_math_log2_f64_bits") fn native_log2_f64_bits(value: u64): u64;
extern c("cyna_std_math_log_f64_bits") fn native_log_f64_bits(value: u64): u64;
extern c("cyna_std_math_exp_f64_bits") fn native_exp_f64_bits(value: u64): u64;
extern c("cyna_std_math_sqrt_f64_bits") fn native_sqrt_f64_bits(value: u64): u64;
extern c("cyna_std_math_pow_f64_bits") fn native_pow_f64_bits(base: u64, exponent: u64): u64;
extern c("cyna_std_math_round_f64_bits") fn native_round_f64_bits(value: u64): u64;
extern c("cyna_std_math_exp2_f64_bits") fn native_exp2_f64_bits(value: u64): u64;
extern c("cyna_std_math_floor_f64_bits") fn native_floor_f64_bits(value: u64): u64;
extern c("cyna_std_math_log2_f32_bits") fn native_log2_f32_bits(value: u32): u32;
extern c("cyna_std_math_log_f32_bits") fn native_log_f32_bits(value: u32): u32;
extern c("cyna_std_math_exp_f32_bits") fn native_exp_f32_bits(value: u32): u32;
extern c("cyna_std_math_sqrt_f32_bits") fn native_sqrt_f32_bits(value: u32): u32;
extern c("cyna_std_math_pow_f32_bits") fn native_pow_f32_bits(base: u32, exponent: u32): u32;
extern c("cyna_std_math_round_f32_bits") fn native_round_f32_bits(value: u32): u32;
extern c("cyna_std_math_exp2_f32_bits") fn native_exp2_f32_bits(value: u32): u32;
extern c("cyna_std_math_floor_f32_bits") fn native_floor_f32_bits(value: u32): u32;
extern c("cyna_std_math_to_f32_bits") fn native_to_f32_bits(value: u64, output: *c_float): c_int;

pub fn log2<T: FloatValue>(value: T): T {
    if (T == f32) {
        return native_log2_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_log2_f64_bits(value as~ u64) as~ f64;
    }
}
// Host libm handles nonfinite inputs and domains: log(0) is -infinity,
// log(negative) is NaN, and exp overflows to positive infinity.
pub fn log<T: FloatValue>(value: T): T {
    if (T == f32) {
        return native_log_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_log_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn exp<T: FloatValue>(value: T): T {
    if (T == f32) {
        return native_exp_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_exp_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn sqrt<T: FloatValue>(value: T): T {
    if (T == f32) {
        return native_sqrt_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_sqrt_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn pow<T: FloatValue>(base: T, exponent: T): T {
    if (T == f32) {
        return native_pow_f32_bits(base as~ u32, exponent as~ u32) as~ f32;
    } else {
        return native_pow_f64_bits(base as~ u64, exponent as~ u64) as~ f64;
    }
}
pub fn round<T: FloatValue>(value: T): T {
    if (T == f32) {
        return native_round_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_round_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn exp2<T: FloatValue>(value: T): T {
    if (T == f32) {
        return native_exp2_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_exp2_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn floor<T: FloatValue>(value: T): T {
    if (T == f32) {
        return native_floor_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_floor_f64_bits(value as~ u64) as~ f64;
    }
}

// Returns none for nonfinite input or a magnitude above the largest finite f32.
pub fn to_f32_rounded(value: f64): ?f32 {
    const zero: c_float = 0.0;
    var output: [1]c_float = [zero];
    if native_to_f32_bits(value as~ u64, output[0..].ptr as~ *c_float) == 0 {
        return none;
    }
    return output[0] as f32;
}
