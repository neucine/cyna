#include "../../../src/runtime/cyna.h"

#ifdef CYNA_FREESTANDING

void cyna_rt_abort(void);
void cyna_rt_writer_write(const char *ptr, int64_t len);

static void cyna_std_prelude_abort(void) {
    cyna_rt_abort();
}

static void cyna_std_prelude_writer_write_unsigned(uint64_t value, int to_stderr) {
    char buf[32];
    int index = (int)sizeof(buf);
    do {
        buf[index - 1] = (char)('0' + (value % 10u));
        value /= 10u;
        index -= 1;
    } while (value != 0);
    if (to_stderr) cyna_rt_stderr_write(buf + index, (int64_t)(sizeof(buf) - (size_t)index));
    else cyna_rt_writer_write(buf + index, (int64_t)(sizeof(buf) - (size_t)index));
}

static void cyna_std_prelude_writer_write_signed(int64_t value, int to_stderr) {
    uint64_t magnitude;
    if (value < 0) {
        if (to_stderr) cyna_rt_stderr_write("-", 1);
        else cyna_rt_writer_write("-", 1);
        magnitude = (uint64_t)(-(value + 1)) + 1u;
    } else {
        magnitude = (uint64_t)value;
    }
    cyna_std_prelude_writer_write_unsigned(magnitude, to_stderr);
}

#else
#include <stddef.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>

void cyna_rt_writer_write(const char *ptr, int64_t len);

static void cyna_std_prelude_abort(void) {
    abort();
}

static void cyna_std_prelude_writer_printf(int to_stderr, const char *format, ...) {
    va_list args;
    va_start(args, format);

    char stack_buf[256];
    va_list count_args;
    va_copy(count_args, args);
    int count = vsnprintf(stack_buf, sizeof(stack_buf), format, count_args);
    va_end(count_args);
    if (count < 0) {
        va_end(args);
        cyna_std_prelude_abort();
    }

    if ((size_t)count < sizeof(stack_buf)) {
        if (to_stderr) cyna_rt_stderr_write(stack_buf, (int64_t)count);
        else cyna_rt_writer_write(stack_buf, (int64_t)count);
        va_end(args);
        return;
    }

    size_t heap_len = (size_t)count + 1;
    char *heap_buf = (char *)cyna_rt_tracked_alloc_site(heap_len, __FILE__, __LINE__, "std.prelude.print.heap");
    if (heap_buf == NULL) {
        if (to_stderr) cyna_rt_stderr_write(stack_buf, (int64_t)(sizeof(stack_buf) - 1));
        else cyna_rt_writer_write(stack_buf, (int64_t)(sizeof(stack_buf) - 1));
        va_end(args);
        return;
    }
    int heap_count = vsnprintf(heap_buf, heap_len, format, args);
    va_end(args);
    if (heap_count < 0) {
        cyna_rt_tracked_free(heap_buf);
        cyna_std_prelude_abort();
    }
    if (to_stderr) cyna_rt_stderr_write(heap_buf, (int64_t)heap_count);
    else cyna_rt_writer_write(heap_buf, (int64_t)heap_count);
    cyna_rt_tracked_free(heap_buf);
}

#endif

uint64_t cyna_std_prelude_hash_char(uint32_t scalar) {
    return (uint64_t)scalar;
}

CynaString cyna_std_prelude_int_to_string(int64_t value, _Bool is_signed) {
    char buf[32];
    int index = (int)sizeof(buf);
    uint64_t magnitude;
    if (is_signed && value < 0) {
        magnitude = (uint64_t)(-(value + 1)) + 1u;
    } else {
        magnitude = (uint64_t)value;
    }
    do {
        buf[index - 1] = (char)('0' + (magnitude % 10u));
        magnitude /= 10u;
        index -= 1;
    } while (magnitude != 0);
    if (is_signed && value < 0) {
        index -= 1;
        buf[index] = '-';
    }
    const int64_t len = (int64_t)(sizeof(buf) - (size_t)index);
    CynaString out = cyna_rt_string_new_uninit(len);
    for (int64_t i = 0; i < len; i += 1) ((char *)out.ptr)[i] = buf[index + i];
    return out;
}

CynaString cyna_std_prelude_bool_to_string(_Bool value) {
    if (value) return cyna_string_make_static("true", 4);
    return cyna_string_make_static("false", 5);
}

/*
 * Encode one Unicode scalar value as UTF-8. `char` values are already valid
 * scalars, so this conversion is total.
 */
CynaString cyna_std_prelude_char_to_string(uint32_t scalar) {
    int64_t len;
    if (scalar <= 0x7f) len = 1;
    else if (scalar <= 0x7ff) len = 2;
    else if (scalar <= 0xffff) len = 3;
    else len = 4;
    CynaString out = cyna_rt_string_new_uninit(len);
    char *bytes = (char *)out.ptr;
    if (len == 1) {
        bytes[0] = (char)scalar;
    } else if (len == 2) {
        bytes[0] = (char)(0xc0 | (scalar >> 6));
        bytes[1] = (char)(0x80 | (scalar & 0x3f));
    } else if (len == 3) {
        bytes[0] = (char)(0xe0 | (scalar >> 12));
        bytes[1] = (char)(0x80 | ((scalar >> 6) & 0x3f));
        bytes[2] = (char)(0x80 | (scalar & 0x3f));
    } else {
        bytes[0] = (char)(0xf0 | (scalar >> 18));
        bytes[1] = (char)(0x80 | ((scalar >> 12) & 0x3f));
        bytes[2] = (char)(0x80 | ((scalar >> 6) & 0x3f));
        bytes[3] = (char)(0x80 | (scalar & 0x3f));
    }
    return out;
}

/*
 * Strict base-10 float scanning shared by the f32 and f64 FromString
 * implementations. The grammar is
 *   [-+] ( digits [ '.' [digits] ] | '.' digits ) ( [eE] [-+] digits )?
 * Hexadecimal floats, infinities, and NaN spellings are rejected so float
 * parsing follows the same strict base-10 rule already used for integers.
 *
 * On success the scan reports the significant digits and the decimal-point
 * position, which the hosted path reparses with strtod for a correctly rounded
 * value. At most 19 significant digits are kept; a longer input is truncated,
 * so a freestanding build may differ from the nearest representable value by
 * one unit in the last place.
 * Returns 0 on success, 1 for malformed input, and 2 for a magnitude above the
 * largest finite f64.
 */
typedef struct {
    char digits[20];
    int digit_count;
    int negative;
    int point;
} CynaDecimalScan;

static int cyna_std_prelude_scan_decimal(const char *ptr, int64_t len, CynaDecimalScan *scan) {
    int64_t index = 0;
    int integer_digits = 0;
    int leading_zeros = 0;
    scan->digit_count = 0;
    scan->negative = 0;
    scan->point = 0;
    if (len <= 0) return 1;
    if (ptr[0] == '-') {
        scan->negative = 1;
        index = 1;
    } else if (ptr[0] == '+') {
        index = 1;
    }
    if (index >= len) return 1;

    for (; index < len && ptr[index] >= '0' && ptr[index] <= '9'; index += 1) {
        integer_digits += 1;
        if (scan->digit_count == 0 && ptr[index] == '0') {
            leading_zeros += 1;
            continue;
        }
        if (scan->digit_count < 19) {
            scan->digits[scan->digit_count] = ptr[index];
            scan->digit_count += 1;
        }
    }

    if (index < len && ptr[index] == '.') {
        index += 1;
        int fraction_digits = 0;
        for (; index < len && ptr[index] >= '0' && ptr[index] <= '9'; index += 1) {
            fraction_digits += 1;
            if (scan->digit_count == 0 && ptr[index] == '0') {
                leading_zeros += 1;
                continue;
            }
            if (scan->digit_count < 19) {
                scan->digits[scan->digit_count] = ptr[index];
                scan->digit_count += 1;
            }
        }
        if (integer_digits == 0 && fraction_digits == 0) return 1;
    } else if (integer_digits == 0) {
        return 1;
    }

    /* value = 0.D1D2... x 10^point with D1 nonzero, so D1 sits at 10^(point-1). */
    scan->point = integer_digits - leading_zeros;

    if (index < len && (ptr[index] == 'e' || ptr[index] == 'E')) {
        index += 1;
        int exponent_negative = 0;
        if (index < len && ptr[index] == '-') {
            exponent_negative = 1;
            index += 1;
        } else if (index < len && ptr[index] == '+') {
            index += 1;
        }
        int exponent_digits = 0;
        long exponent_value = 0;
        for (; index < len && ptr[index] >= '0' && ptr[index] <= '9'; index += 1) {
            exponent_digits += 1;
            if (exponent_value < 1000000L) {
                exponent_value = exponent_value * 10L + (long)(ptr[index] - '0');
            }
        }
        if (exponent_digits == 0) return 1;
        scan->point += exponent_negative ? (int)(-exponent_value) : (int)exponent_value;
    }
    if (index != len) return 1;

    if (scan->digit_count == 0) {
        /* Zero of any spelling, for example "0.000e+9". */
        scan->point = 0;
        return 0;
    }
    /* The magnitude is at least 10^(point-1), so this bounds overflow. */
    if (scan->point > 309) return 2;
    return 0;
}

/*
 * Parse a strict base-10 f64. Returns 0 on success, 1 for malformed input, and
 * 2 for overflow. Hosted builds validate the grammar and let libc strtod round
 * the text. Freestanding targets do not have floating-point ABI support for
 * this conversion, so they report invalid input instead.
 */
int cyna_std_prelude_parse_f64(CynaBytes text, double *out) {
#ifdef CYNA_FREESTANDING
    (void)text;
    (void)out;
    return 1;
#else
    CynaDecimalScan scan;
    const int status = cyna_std_prelude_scan_decimal((const char *)text.ptr, text.len, &scan);
    if (status != 0) return status;
    /* The scanner already proved the grammar and bounded the magnitude, so a
     * direct strtod on the exact text gives the correctly rounded result for
     * any realistic input length. */
    if (text.len < 1024) {
        char exact[1024];
        const int64_t len = text.len;
        for (int64_t i = 0; i < len; i += 1) exact[i] = text.ptr[i];
        exact[len] = '\0';
        char *end = NULL;
        const double value = strtod(exact, &end);
        if (end == NULL || *end != '\0') return 1;
        if (value == 1.0 / 0.0 || value == -1.0 / 0.0) return 2;
        *out = value;
        return 0;
    }
    /* Inputs longer than 1024 bytes keep only 19 significant digits, so the
     * result may differ from the nearest f64 by one unit in the last place. */
    char buffer[64];
    int length = 0;
    buffer[length++] = scan.negative ? '-' : '+';
    if (scan.digit_count == 0) {
        buffer[length++] = '0';
    } else {
        for (int i = 0; i < scan.digit_count; i += 1) buffer[length++] = scan.digits[i];
    }
    buffer[length++] = '.';
    buffer[length++] = '0';
    buffer[length++] = 'e';
    const int scale = scan.point - scan.digit_count;
    if (scale < 0) {
        buffer[length++] = '-';
        length += snprintf(buffer + length, sizeof(buffer) - (size_t)length, "%d", -scale);
    } else {
        length += snprintf(buffer + length, sizeof(buffer) - (size_t)length, "%d", scale);
    }
    buffer[length] = '\0';
    char *end = NULL;
    const double value = strtod(buffer, &end);
    if (end == NULL || *end != '\0') return 1;
    if (value == 1.0 / 0.0 || value == -1.0 / 0.0) return 2;
    *out = value;
    return 0;
#endif
}

/* Parse a strict base-10 f32. Returns 2 for a magnitude above the f32 range. */
int cyna_std_prelude_parse_f32(CynaBytes text, float *out) {
#ifdef CYNA_FREESTANDING
    (void)text;
    (void)out;
    return 1;
#else
    CynaDecimalScan scan;
    int status = cyna_std_prelude_scan_decimal((const char *)text.ptr, text.len, &scan);
    if (status != 0) return status;
    if (text.len < 1024) {
        char exact[1024];
        const int64_t len = text.len;
        for (int64_t i = 0; i < len; i += 1) exact[i] = text.ptr[i];
        exact[len] = '\0';
        char *end = NULL;
        const float value = strtof(exact, &end);
        if (end == NULL || *end != '\0') return 1;
        if (value > 3.4028234663852886e38f || value < -3.4028234663852886e38f) return 2;
        *out = value;
        return 0;
    }
    double value = 0.0;
    status = cyna_std_prelude_parse_f64(text, &value);
    if (status != 0) return status;
    if (value > 3.4028234663852886e38 || value < -3.4028234663852886e38) return 2;
    *out = (float)value;
    return 0;
#endif
}

void cyna_std_prelude_print_string(CynaString value) {
    cyna_rt_writer_write(value.ptr, cyna_string_logical_len(value));
}

void cyna_std_prelude_print_int(int64_t value, _Bool is_signed) {
#ifdef CYNA_FREESTANDING
    if (is_signed) {
        cyna_std_prelude_writer_write_signed(value, 0);
        return;
    }
    cyna_std_prelude_writer_write_unsigned((uint64_t)value, 0);
#else
    if (is_signed) {
        cyna_std_prelude_writer_printf(0, "%lld", (long long)value);
        return;
    }
    cyna_std_prelude_writer_printf(0, "%llu", (unsigned long long)(uint64_t)value);
#endif
}

void cyna_std_prelude_print_bool(_Bool value) {
    cyna_rt_writer_write(value ? "true" : "false", value ? 4 : 5);
}

void cyna_std_prelude_print_newline(void) {
    cyna_rt_writer_write("\n", 1);
}

void cyna_std_prelude_eprint_string(CynaString value) {
    cyna_rt_stderr_write(value.ptr, cyna_string_logical_len(value));
}

void cyna_std_prelude_eprint_int(int64_t value, _Bool is_signed) {
#ifdef CYNA_FREESTANDING
    if (is_signed) cyna_std_prelude_writer_write_signed(value, 1);
    else cyna_std_prelude_writer_write_unsigned((uint64_t)value, 1);
#else
    if (is_signed) cyna_std_prelude_writer_printf(1, "%lld", (long long)value);
    else cyna_std_prelude_writer_printf(1, "%llu", (unsigned long long)(uint64_t)value);
#endif
}

void cyna_std_prelude_eprint_bool(_Bool value) {
    cyna_rt_stderr_write(value ? "true" : "false", value ? 4 : 5);
}

void cyna_std_prelude_eprint_newline(void) {
    cyna_rt_stderr_write("\n", 1);
}

void cyna_std_prelude_panic(CynaString message) {
    cyna_rt_writer_write("panic: ", 7);
    cyna_rt_writer_write(message.ptr, cyna_string_logical_len(message));
    cyna_rt_writer_write("\n", 1);
    cyna_rt_language_fail();
}
