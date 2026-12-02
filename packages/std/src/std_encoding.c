#include "../../../src/runtime/cyna.h"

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
    int reason = cyna_runtime_utf8_first_issue((const unsigned char *)bytes.ptr, (size_t)bytes.len, &offset);
    if (reason < 0) return out;
    out.is_some = 1;
    out.value.offset = offset;
    out.value.reason = reason;
    return out;
}
