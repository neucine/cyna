#include "../../../src/runtime/cyna.h"

#ifdef CYNA_FREESTANDING

void cyna_runtime_abort(void);
void cyna_runtime_writer_write(const char *ptr, int64_t len);

static void cyna_std_prelude_abort(void) {
    cyna_runtime_abort();
}

static void cyna_std_prelude_writer_write_unsigned(uint64_t value, int to_stderr) {
    char buf[32];
    int index = (int)sizeof(buf);
    do {
        buf[index - 1] = (char)('0' + (value % 10u));
        value /= 10u;
        index -= 1;
    } while (value != 0);
    if (to_stderr) cyna_runtime_stderr_write(buf + index, (int64_t)(sizeof(buf) - (size_t)index));
    else cyna_runtime_writer_write(buf + index, (int64_t)(sizeof(buf) - (size_t)index));
}

static void cyna_std_prelude_writer_write_signed(int64_t value, int to_stderr) {
    uint64_t magnitude;
    if (value < 0) {
        if (to_stderr) cyna_runtime_stderr_write("-", 1);
        else cyna_runtime_writer_write("-", 1);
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

void cyna_runtime_writer_write(const char *ptr, int64_t len);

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
        if (to_stderr) cyna_runtime_stderr_write(stack_buf, (int64_t)count);
        else cyna_runtime_writer_write(stack_buf, (int64_t)count);
        va_end(args);
        return;
    }

    size_t heap_len = (size_t)count + 1;
    char *heap_buf = (char *)cyna_runtime_tracked_alloc_site(heap_len, __FILE__, __LINE__, "std.prelude.print.heap");
    if (heap_buf == NULL) {
        if (to_stderr) cyna_runtime_stderr_write(stack_buf, (int64_t)(sizeof(stack_buf) - 1));
        else cyna_runtime_writer_write(stack_buf, (int64_t)(sizeof(stack_buf) - 1));
        va_end(args);
        return;
    }
    int heap_count = vsnprintf(heap_buf, heap_len, format, args);
    va_end(args);
    if (heap_count < 0) {
        cyna_runtime_tracked_free(heap_buf);
        cyna_std_prelude_abort();
    }
    if (to_stderr) cyna_runtime_stderr_write(heap_buf, (int64_t)heap_count);
    else cyna_runtime_writer_write(heap_buf, (int64_t)heap_count);
    cyna_runtime_tracked_free(heap_buf);
}

#endif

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
    CynaString out = cyna_runtime_string_new_uninit(len);
    for (int64_t i = 0; i < len; i += 1) ((char *)out.ptr)[i] = buf[index + i];
    return out;
}

CynaString cyna_std_prelude_bool_to_string(_Bool value) {
    if (value) return cyna_string_make_static("true", 4);
    return cyna_string_make_static("false", 5);
}

void cyna_std_prelude_print_string(CynaString value) {
    cyna_runtime_writer_write(value.ptr, cyna_string_logical_len(value));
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
    cyna_runtime_writer_write(value ? "true" : "false", value ? 4 : 5);
}

void cyna_std_prelude_print_newline(void) {
    cyna_runtime_writer_write("\n", 1);
}

void cyna_std_prelude_eprint_string(CynaString value) {
    cyna_runtime_stderr_write(value.ptr, cyna_string_logical_len(value));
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
    cyna_runtime_stderr_write(value ? "true" : "false", value ? 4 : 5);
}

void cyna_std_prelude_eprint_newline(void) {
    cyna_runtime_stderr_write("\n", 1);
}

void cyna_std_prelude_panic(CynaString message) {
    cyna_runtime_writer_write("panic: ", 7);
    cyna_runtime_writer_write(message.ptr, cyna_string_logical_len(message));
    cyna_runtime_writer_write("\n", 1);
    cyna_runtime_language_fail();
}
