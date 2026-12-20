//! Hosted scalar math functions for f16, bf16, f32, and f64 values.
//! f16 and bf16 operations promote through f32 and round back to their format.

pub union FloatValue = f16 | bf16 | f32 | f64;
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
extern c("cyna_std_math_f16_to_f32_bits") fn native_f16_to_f32_bits(value: u16): u32;
extern c("cyna_std_math_bf16_to_f32_bits") fn native_bf16_to_f32_bits(value: u16): u32;
extern c("cyna_std_math_f32_to_f16_bits") fn native_f32_to_f16_bits(value: u32): u16;
extern c("cyna_std_math_f32_to_bf16_bits") fn native_f32_to_bf16_bits(value: u32): u16;
extern c("cyna_std_math_fma_f64_bits") fn native_fma_f64_bits(first: u64, second: u64, addend: u64): u64;
extern c("cyna_std_math_fma_f32_bits") fn native_fma_f32_bits(first: u32, second: u32, addend: u32): u32;
extern c("cyna_std_math_tanh_f64_bits") fn native_tanh_f64_bits(value: u64): u64;
extern c("cyna_std_math_tanh_f32_bits") fn native_tanh_f32_bits(value: u32): u32;
extern c("cyna_std_math_erf_f64_bits") fn native_erf_f64_bits(value: u64): u64;
extern c("cyna_std_math_erf_f32_bits") fn native_erf_f32_bits(value: u32): u32;
extern c("cyna_std_math_sin_f64_bits") fn native_sin_f64_bits(value: u64): u64;
extern c("cyna_std_math_sin_f32_bits") fn native_sin_f32_bits(value: u32): u32;
extern c("cyna_std_math_cos_f64_bits") fn native_cos_f64_bits(value: u64): u64;
extern c("cyna_std_math_cos_f32_bits") fn native_cos_f32_bits(value: u32): u32;

fn to_f32<T: FloatValue>(value: T): f32 {
    if (T == f16) {
        return native_f16_to_f32_bits(value as~ u16) as~ f32;
    }
    if (T == bf16) {
        return native_bf16_to_f32_bits(value as~ u16) as~ f32;
    }
    if (T == f32) {
        return value;
    }
    return value as f32;
}

fn from_f32<T: FloatValue>(value: f32): T {
    if (T == f16) {
        return native_f32_to_f16_bits(value as~ u32) as~ f16;
    }
    if (T == bf16) {
        return native_f32_to_bf16_bits(value as~ u32) as~ bf16;
    }
    if (T == f32) {
        return value;
    }
    return value as f64 as T;
}

pub fn log2<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(log2<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(log2<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_log2_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_log2_f64_bits(value as~ u64) as~ f64;
    }
}
// Host libm handles nonfinite inputs and domains: log(0) is -infinity,
// log(negative) is NaN, and exp overflows to positive infinity.
pub fn log<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(log<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(log<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_log_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_log_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn exp<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(exp<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(exp<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_exp_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_exp_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn sqrt<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(sqrt<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(sqrt<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_sqrt_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_sqrt_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn pow<T: FloatValue>(base: T, exponent: T): T {
    if (T == f16) {
        return from_f32<T>(pow<f32>(to_f32(base), to_f32(exponent)));
    } else if (T == bf16) {
        return from_f32<T>(pow<f32>(to_f32(base), to_f32(exponent)));
    } else if (T == f32) {
        return native_pow_f32_bits(base as~ u32, exponent as~ u32) as~ f32;
    } else {
        return native_pow_f64_bits(base as~ u64, exponent as~ u64) as~ f64;
    }
}
pub fn round<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(round<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(round<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_round_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_round_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn exp2<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(exp2<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(exp2<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_exp2_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_exp2_f64_bits(value as~ u64) as~ f64;
    }
}
pub fn floor<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(floor<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(floor<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_floor_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_floor_f64_bits(value as~ u64) as~ f64;
    }
}

// Returns none for nonfinite input or a magnitude above the largest finite f32.
pub fn f64_to_f32_rounded(value: f64): ?f32 {
    const zero: c_float = 0.0;
    var output: [1]c_float = [zero];
    if native_to_f32_bits(value as~ u64, output[0..].ptr as~ *c_float) == 0 {
        return none;
    }
    return output[0] as f32;
}

pub fn to_f32_rounded(value: f64): ?f32 {
    return f64_to_f32_rounded(value);
}

pub fn f64_to_f16_rounded(value: f64): ?f16 {
    if value > 65504.0 or value < -65504.0 {
        return none;
    }
    if f64_to_f32_rounded(value) is narrowed_f32 {
        const narrowed = native_f32_to_f16_bits(narrowed_f32 as~ u32);
        return narrowed as~ f16;
    }
    return none;
}

pub fn f64_to_bf16_rounded(value: f64): ?bf16 {
    if value > 338953138925153550000000000000000000000.0 or
    value < -338953138925153550000000000000000000000.0 {
        return none;
    }
    if f64_to_f32_rounded(value) is narrowed_f32 {
        const narrowed = native_f32_to_bf16_bits(narrowed_f32 as~ u32);
        return narrowed as~ bf16;
    }
    return none;
}

pub fn f16_to_f32(value: f16): f32 {
    return native_f16_to_f32_bits(value as~ u16) as~ f32;
}

pub fn bf16_to_f32(value: bf16): f32 {
    return native_bf16_to_f32_bits(value as~ u16) as~ f32;
}

pub fn f32_to_f64(value: f32): f64 {
    return value as f64;
}

pub fn fma<T: FloatValue>(first: T, second: T, addend: T): T {
    if (T == f16) {
        return from_f32<T>(fma<f32>(to_f32(first), to_f32(second), to_f32(addend)));
    }
    if (T == bf16) {
        return from_f32<T>(fma<f32>(to_f32(first), to_f32(second), to_f32(addend)));
    }
    if (T == f32) {
        return native_fma_f32_bits(first as~ u32, second as~ u32, addend as~ u32) as~ f32;
    }
    return native_fma_f64_bits(first as~ u64, second as~ u64, addend as~ u64) as~ f64;
}

pub fn sigmoid<T: FloatValue>(value: T): T {
    const zero: T = 0.0;
    const one: T = 1.0;
    if value >= zero {
        return one / (one + exp(-value));
    }
    const exponential = exp(value);
    return exponential / (one + exponential);
}

pub fn silu<T: FloatValue>(value: T): T {
    return value * sigmoid(value);
}

pub fn gelu<T: FloatValue>(value: T): T {
    const half: T = 0.5;
    const one: T = 1.0;
    const cubic: T = 0.044715;
    const coefficient: T = 0.7978845608028654;
    return half * value * (one + tanh(coefficient * (value + cubic * value * value * value)));
}

pub fn tanh<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(tanh<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(tanh<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_tanh_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_tanh_f64_bits(value as~ u64) as~ f64;
    }
}

pub fn erf<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(erf<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(erf<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_erf_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_erf_f64_bits(value as~ u64) as~ f64;
    }
}

pub fn sin<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(sin<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(sin<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_sin_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_sin_f64_bits(value as~ u64) as~ f64;
    }
}

pub fn cos<T: FloatValue>(value: T): T {
    if (T == f16) {
        return from_f32<T>(cos<f32>(to_f32(value)));
    } else if (T == bf16) {
        return from_f32<T>(cos<f32>(to_f32(value)));
    } else if (T == f32) {
        return native_cos_f32_bits(value as~ u32) as~ f32;
    } else {
        return native_cos_f64_bits(value as~ u64) as~ f64;
    }
}
