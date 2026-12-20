#include <math.h>
#include <float.h>
#include <stdint.h>
#include <string.h>

// The Cyna wrappers pass IEEE bit patterns across the C boundary. Passing the
// float values directly would require a checked float-to-float cast, which
// traps on NaN and infinity even though the host math library returns them as
// ordinary values.
static double cyna_std_math_f64_from_bits(uint64_t bits) {
    double value;
    memcpy(&value, &bits, sizeof(value));
    return value;
}

static uint64_t cyna_std_math_f64_to_bits(double value) {
    uint64_t bits;
    memcpy(&bits, &value, sizeof(bits));
    return bits;
}

static float cyna_std_math_f32_from_bits(uint32_t bits) {
    float value;
    memcpy(&value, &bits, sizeof(value));
    return value;
}

static uint32_t cyna_std_math_f32_to_bits(float value) {
    uint32_t bits;
    memcpy(&bits, &value, sizeof(bits));
    return bits;
}

uint64_t cyna_std_math_log2_f64_bits(uint64_t value_bits) {
    return cyna_std_math_f64_to_bits(log2(cyna_std_math_f64_from_bits(value_bits)));
}
uint64_t cyna_std_math_log_f64_bits(uint64_t value_bits) {
    return cyna_std_math_f64_to_bits(log(cyna_std_math_f64_from_bits(value_bits)));
}
uint64_t cyna_std_math_exp_f64_bits(uint64_t value_bits) {
    return cyna_std_math_f64_to_bits(exp(cyna_std_math_f64_from_bits(value_bits)));
}
uint64_t cyna_std_math_sqrt_f64_bits(uint64_t value_bits) {
    return cyna_std_math_f64_to_bits(sqrt(cyna_std_math_f64_from_bits(value_bits)));
}
uint64_t cyna_std_math_pow_f64_bits(uint64_t base_bits, uint64_t exponent_bits) {
    return cyna_std_math_f64_to_bits(pow(
        cyna_std_math_f64_from_bits(base_bits),
        cyna_std_math_f64_from_bits(exponent_bits)
    ));
}
uint64_t cyna_std_math_round_f64_bits(uint64_t value_bits) {
    return cyna_std_math_f64_to_bits(round(cyna_std_math_f64_from_bits(value_bits)));
}
uint64_t cyna_std_math_exp2_f64_bits(uint64_t value_bits) {
    return cyna_std_math_f64_to_bits(exp2(cyna_std_math_f64_from_bits(value_bits)));
}
uint64_t cyna_std_math_floor_f64_bits(uint64_t value_bits) {
    return cyna_std_math_f64_to_bits(floor(cyna_std_math_f64_from_bits(value_bits)));
}

uint32_t cyna_std_math_log2_f32_bits(uint32_t value_bits) {
    return cyna_std_math_f32_to_bits(log2f(cyna_std_math_f32_from_bits(value_bits)));
}
uint32_t cyna_std_math_log_f32_bits(uint32_t value_bits) {
    return cyna_std_math_f32_to_bits(logf(cyna_std_math_f32_from_bits(value_bits)));
}
uint32_t cyna_std_math_exp_f32_bits(uint32_t value_bits) {
    return cyna_std_math_f32_to_bits(expf(cyna_std_math_f32_from_bits(value_bits)));
}
uint32_t cyna_std_math_sqrt_f32_bits(uint32_t value_bits) {
    return cyna_std_math_f32_to_bits(sqrtf(cyna_std_math_f32_from_bits(value_bits)));
}
uint32_t cyna_std_math_pow_f32_bits(uint32_t base_bits, uint32_t exponent_bits) {
    return cyna_std_math_f32_to_bits(powf(
        cyna_std_math_f32_from_bits(base_bits),
        cyna_std_math_f32_from_bits(exponent_bits)
    ));
}
uint32_t cyna_std_math_round_f32_bits(uint32_t value_bits) {
    return cyna_std_math_f32_to_bits(roundf(cyna_std_math_f32_from_bits(value_bits)));
}
uint32_t cyna_std_math_exp2_f32_bits(uint32_t value_bits) {
    return cyna_std_math_f32_to_bits(exp2f(cyna_std_math_f32_from_bits(value_bits)));
}
uint32_t cyna_std_math_floor_f32_bits(uint32_t value_bits) {
    return cyna_std_math_f32_to_bits(floorf(cyna_std_math_f32_from_bits(value_bits)));
}

int cyna_std_math_to_f32_bits(uint64_t value_bits, float *output) {
    double value = cyna_std_math_f64_from_bits(value_bits);
    if (!output || !isfinite(value) || value > FLT_MAX || value < -FLT_MAX) return 0;
    // The host's default IEEE rounding mode rounds to nearest, ties to even.
    *output = (float)value;
    return 1;
}

static float cyna_std_math_f16_from_bits(uint16_t bits) {
    uint32_t sign = (uint32_t)(bits & 0x8000) << 16;
    uint32_t exponent = (bits >> 10) & 0x1f;
    uint32_t fraction = bits & 0x3ff;
    uint32_t result;
    if (exponent == 0) {
        if (fraction == 0) result = sign;
        else {
            int shift = 0;
            while ((fraction & 0x400) == 0) { fraction <<= 1; shift++; }
            result = sign | ((uint32_t)(127 - 15 - shift + 1) << 23) | ((fraction & 0x3ff) << 13);
        }
    } else if (exponent == 0x1f) {
        result = sign | 0x7f800000 | (fraction << 13);
    } else {
        result = sign | ((exponent + 112) << 23) | (fraction << 13);
    }
    return cyna_std_math_f32_from_bits(result);
}

static float cyna_std_math_bf16_from_bits(uint16_t bits) {
    return cyna_std_math_f32_from_bits((uint32_t)bits << 16);
}

static uint16_t cyna_std_math_f32_to_f16(float value) {
    uint32_t bits = cyna_std_math_f32_to_bits(value);
    uint32_t sign = (bits >> 16) & 0x8000;
    int exponent = (int)((bits >> 23) & 0xff) - 127 + 15;
    uint32_t fraction = bits & 0x7fffff;
    if (exponent <= 0) {
        if (exponent < -10) return (uint16_t)sign;
        fraction |= 0x800000;
        uint32_t shifted = fraction >> (14 - exponent);
        if ((fraction >> (13 - exponent)) & 1) shifted++;
        return (uint16_t)(sign | shifted);
    }
    if (exponent >= 31) {
        if (fraction != 0) return (uint16_t)(sign | 0x7e00 | (fraction >> 13));
        return (uint16_t)(sign | 0x7c00);
    }
    uint16_t result = (uint16_t)(sign | ((uint32_t)exponent << 10) | (fraction >> 13));
    if ((fraction & 0x1000) && (((fraction & 0x1fff) != 0) || (result & 1))) result++;
    return result;
}

static uint16_t cyna_std_math_f32_to_bf16(float value) {
    uint32_t bits = cyna_std_math_f32_to_bits(value);
    uint32_t upper = bits >> 16;
    uint32_t lower = bits & 0xffff;
    if (lower > 0x8000 || (lower == 0x8000 && (upper & 1))) upper++;
    return (uint16_t)upper;
}

uint32_t cyna_std_math_f16_to_f32_bits(uint16_t value) {
    return cyna_std_math_f32_to_bits(cyna_std_math_f16_from_bits(value));
}
uint32_t cyna_std_math_bf16_to_f32_bits(uint16_t value) {
    return cyna_std_math_f32_to_bits(cyna_std_math_bf16_from_bits(value));
}
uint16_t cyna_std_math_f32_to_f16_bits(uint32_t value) {
    return cyna_std_math_f32_to_f16(cyna_std_math_f32_from_bits(value));
}
uint16_t cyna_std_math_f32_to_bf16_bits(uint32_t value) {
    return cyna_std_math_f32_to_bf16(cyna_std_math_f32_from_bits(value));
}

uint64_t cyna_std_math_fma_f64_bits(uint64_t first, uint64_t second, uint64_t addend) {
    return cyna_std_math_f64_to_bits(fma(cyna_std_math_f64_from_bits(first), cyna_std_math_f64_from_bits(second), cyna_std_math_f64_from_bits(addend)));
}
uint32_t cyna_std_math_fma_f32_bits(uint32_t first, uint32_t second, uint32_t addend) {
    return cyna_std_math_f32_to_bits(fmaf(cyna_std_math_f32_from_bits(first), cyna_std_math_f32_from_bits(second), cyna_std_math_f32_from_bits(addend)));
}
#define CYNA_STD_MATH_UNARY_BITS(name) \
uint64_t cyna_std_math_##name##_f64_bits(uint64_t value) { return cyna_std_math_f64_to_bits(name(cyna_std_math_f64_from_bits(value))); } \
uint32_t cyna_std_math_##name##_f32_bits(uint32_t value) { return cyna_std_math_f32_to_bits(name##f(cyna_std_math_f32_from_bits(value))); }
CYNA_STD_MATH_UNARY_BITS(tanh)
CYNA_STD_MATH_UNARY_BITS(erf)
CYNA_STD_MATH_UNARY_BITS(sin)
CYNA_STD_MATH_UNARY_BITS(cos)
