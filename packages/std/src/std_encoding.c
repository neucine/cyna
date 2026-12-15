#include "../../../src/runtime/cyna.h"
#include <limits.h>

typedef struct {
    size_t offset;
    int32_t reason;
} CynaUtf8Issue;

typedef struct {
    uint8_t is_some;
    CynaUtf8Issue value;
} CynaOptionalUtf8Issue;

CynaOptionalUtf8Issue cyna_std_encoding_utf8_first_error(CynaBytes bytes) {
    CynaOptionalUtf8Issue out = {0};
    if (bytes.len < 0) return out;
    size_t offset = 0;
    int reason = cyna_rt_utf8_first_issue((const unsigned char *)bytes.ptr, (size_t)bytes.len, &offset);
    if (reason < 0) return out;
    out.is_some = 1;
    out.value.offset = offset;
    out.value.reason = reason;
    return out;
}

CynaString cyna_std_encoding_encode_hex_raw(CynaBytes bytes) {
    if (bytes.len < 0 || bytes.len > INT64_MAX / 2) {
        cyna_rt_abort();
    }
    const int64_t length = bytes.len * 2;
    CynaString out = cyna_rt_string_new_uninit(length);
    char *output = (char *)out.ptr;
    static const char digits[] = "0123456789abcdef";
    for (int64_t index = 0; index < bytes.len; index += 1) {
        const unsigned char byte = bytes.ptr[index];
        output[index * 2] = digits[byte >> 4];
        output[index * 2 + 1] = digits[byte & 15];
    }
    return out;
}
