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
