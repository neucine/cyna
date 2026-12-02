#include "../../../src/runtime/cyna.h"
#include <string.h>

typedef struct {
    CynaString *ptr;
    int64_t len;
} CynaStringSlice;

typedef struct {
    uint8_t is_some;
    CynaString value;
} CynaOptionalString;

typedef enum {
    CYNA_PATH_INCOMPATIBLE_ROOTS = 0,
    CYNA_PATH_UNSUPPORTED_PATH = 1,
} CynaPathError;

typedef struct {
    uint8_t is_ok;
    CynaString ok;
    int32_t err;
} CynaResultStringPathError;

static uint8_t cyna_path_is_separator(char ch) {
#ifdef _WIN32
    return ch == '/' || ch == '\\';
#else
    return ch == '/';
#endif
}

static uint8_t cyna_path_is_absolute_bytes(const char *ptr, int64_t len) {
    if (len > 0 && cyna_path_is_separator(ptr[0])) return 1;
#ifdef _WIN32
    if (len >= 3 && ((ptr[0] >= 'A' && ptr[0] <= 'Z') || (ptr[0] >= 'a' && ptr[0] <= 'z')) && ptr[1] == ':' && cyna_path_is_separator(ptr[2])) return 1;
#endif
    return 0;
}

static int64_t cyna_path_root_length(const char *ptr, int64_t len) {
#ifdef _WIN32
    if (len >= 3 && ((ptr[0] >= 'A' && ptr[0] <= 'Z') || (ptr[0] >= 'a' && ptr[0] <= 'z')) && ptr[1] == ':' && cyna_path_is_separator(ptr[2])) return 3;
#endif
    return len > 0 && cyna_path_is_separator(ptr[0]) ? 1 : 0;
}

static CynaString cyna_path_copy(const char *ptr, int64_t len) {
    CynaString out = cyna_runtime_string_new_uninit(len);
    if (len != 0) memcpy((char *)out.ptr, ptr, (size_t)len);
    return out;
}

static int64_t cyna_trim_trailing_slashes(const char *ptr, int64_t len) {
    const int64_t root_len = cyna_path_root_length(ptr, len);
    while (len > root_len && cyna_path_is_separator(ptr[len - 1])) len -= 1;
    return len;
}

static int64_t cyna_skip_leading_slashes(const char *ptr, int64_t len) {
    int64_t index = 0;
    while (index < len && cyna_path_is_separator(ptr[index])) index += 1;
    return index;
}

static int64_t cyna_basename_start(const char *ptr, int64_t len) {
    int64_t start = len;
    while (start > 0 && !cyna_path_is_separator(ptr[start - 1])) start -= 1;
    return start;
}

static int64_t cyna_extension_dot(const char *ptr, int64_t start, int64_t len) {
    int64_t dot = len;
    while (dot > start && ptr[dot - 1] != '.') dot -= 1;
    if (dot <= start) return -1;
    dot -= 1;
    if (dot == start) return -1;
    if (dot == len - 1) return -1;
    return dot;
}

static void cyna_path_append_separator(char *output, int64_t *written) {
#ifdef _WIN32
    output[(*written)++] = '\\';
#else
    output[(*written)++] = '/';
#endif
}

static uint8_t cyna_path_component_is_parent(
    const char *output,
    int64_t component_start,
    int64_t written
) {
    while (component_start < written && cyna_path_is_separator(output[component_start])) {
        component_start += 1;
    }
    return written - component_start == 2 &&
        output[component_start] == '.' &&
        output[component_start + 1] == '.';
}

CynaString cyna_std_path_normalize(CynaString path) {
    const char *input = path.ptr;
    const int64_t len = cyna_string_logical_len(path);
    if (len == 0) {
        cyna_string_release(path);
        return cyna_path_copy(".", 1);
    }

#ifdef _WIN32
    if (len >= 4 && cyna_path_is_separator(input[0]) && cyna_path_is_separator(input[1])) {
        if ((input[2] == '?' || input[2] == '.') && cyna_path_is_separator(input[3])) {
            CynaString unchanged = cyna_path_copy(input, len);
            cyna_string_release(path);
            return unchanged;
        }
    }
#endif

    char *buffer = (char *)cyna_runtime_tracked_alloc_site(
        (size_t)len + 2u, __FILE__, __LINE__, "std.path.normalize.output");
    int64_t *component_bases = (int64_t *)cyna_runtime_tracked_alloc_site(
        ((size_t)len + 1u) * sizeof(int64_t), __FILE__, __LINE__, "std.path.normalize.components");
    if (buffer == NULL || component_bases == NULL) {
        cyna_runtime_tracked_free(buffer);
        cyna_runtime_tracked_free(component_bases);
        cyna_string_release(path);
        return cyna_path_copy("", 0);
    }

    int64_t index = 0;
    int64_t written = 0;
    int64_t component_count = 0;
    uint8_t absolute = 0;
    uint8_t drive_relative = 0;
    int64_t prefix_end = 0;

#ifdef _WIN32
    if (len >= 2 && ((input[0] >= 'A' && input[0] <= 'Z') ||
                     (input[0] >= 'a' && input[0] <= 'z')) && input[1] == ':') {
        buffer[written++] = input[0];
        buffer[written++] = ':';
        index = 2;
        prefix_end = 2;
        if (index < len && cyna_path_is_separator(input[index])) {
            cyna_path_append_separator(buffer, &written);
            index += 1;
            while (index < len && cyna_path_is_separator(input[index])) index += 1;
            absolute = 1;
        } else {
            drive_relative = 1;
        }
    } else if (len >= 2 && cyna_path_is_separator(input[0]) && cyna_path_is_separator(input[1])) {
        buffer[written++] = '\\';
        buffer[written++] = '\\';
        index = cyna_skip_leading_slashes(input, len);
        const int64_t server_start = index;
        while (index < len && !cyna_path_is_separator(input[index])) index += 1;
        if (index == server_start) {
            index = len;
        } else {
            memcpy(buffer + written, input + server_start, (size_t)(index - server_start));
            written += index - server_start;
            if (index < len) {
                cyna_path_append_separator(buffer, &written);
                while (index < len && cyna_path_is_separator(input[index])) index += 1;
                const int64_t share_start = index;
                while (index < len && !cyna_path_is_separator(input[index])) index += 1;
                if (index > share_start) {
                    memcpy(buffer + written, input + share_start, (size_t)(index - share_start));
                    written += index - share_start;
                } else {
                    index = len;
                }
            }
        }
        absolute = 1;
    } else if (len > 0 && cyna_path_is_separator(input[0])) {
        cyna_path_append_separator(buffer, &written);
        index = cyna_skip_leading_slashes(input, len);
        absolute = 1;
    }
#else
    if (len > 0 && cyna_path_is_separator(input[0])) {
        const int64_t leading = cyna_skip_leading_slashes(input, len);
        buffer[written++] = '/';
        if (leading == 2) buffer[written++] = '/';
        index = leading;
        absolute = 1;
    }
#endif
    prefix_end = written;

    while (index < len) {
        while (index < len && cyna_path_is_separator(input[index])) index += 1;
        const int64_t component_start = index;
        while (index < len && !cyna_path_is_separator(input[index])) index += 1;
        const int64_t component_len = index - component_start;
        if (component_len == 0) continue;

        const uint8_t dot = component_len == 1 && input[component_start] == '.';
        const uint8_t dot_dot = component_len == 2 &&
            input[component_start] == '.' && input[component_start + 1] == '.';
        if (dot) continue;
        if (dot_dot) {
            const uint8_t top_is_parent = component_count > 0 &&
                cyna_path_component_is_parent(
                    buffer,
                    component_bases[component_count - 1],
                    written
                );
            if (component_count > 0 && !top_is_parent) {
                written = component_bases[component_count - 1];
                component_count -= 1;
                continue;
            }
            if (absolute) continue;
        }

        component_bases[component_count] = written;
        if ((component_count > 0 || !drive_relative) &&
            written > 0 && !cyna_path_is_separator(buffer[written - 1])) {
            cyna_path_append_separator(buffer, &written);
        }
        memcpy(buffer + written, input + component_start, (size_t)component_len);
        written += component_len;
        component_count += 1;
    }

    if (component_count == 0 && written == prefix_end) {
        if (absolute) {
            // The root prefix is a complete path.
        } else if (drive_relative) {
            // `C:` already names the current directory on that drive.
        } else {
            buffer[written++] = '.';
        }
    }

    const uint8_t input_trailing = cyna_path_is_separator(input[len - 1]);
    if (input_trailing && written > 0 && !cyna_path_is_separator(buffer[written - 1])) {
        cyna_path_append_separator(buffer, &written);
    }

    CynaString output = cyna_path_copy(buffer, written);
    cyna_runtime_tracked_free(buffer);
    cyna_runtime_tracked_free(component_bases);
    cyna_string_release(path);
    return output;
}

typedef enum {
    CYNA_PATH_ROOT_RELATIVE = 0,
    CYNA_PATH_ROOT_UNIX,
    CYNA_PATH_ROOT_UNIX_DOUBLE,
    CYNA_PATH_ROOT_WINDOWS_DRIVE_ROOTED,
    CYNA_PATH_ROOT_WINDOWS_DRIVE_RELATIVE,
    CYNA_PATH_ROOT_WINDOWS_UNC,
    CYNA_PATH_ROOT_WINDOWS_ROOTED,
} CynaPathRootKind;

typedef struct {
    CynaPathRootKind kind;
    int64_t end;
    char drive;
    uint8_t unsupported;
} CynaPathRoot;

typedef struct {
    const char *text;
    int64_t pos;
    int64_t end;
    const char *component;
    int64_t component_len;
    uint8_t has_component;
} CynaPathComponentIter;

static CynaResultStringPathError cyna_std_path_result_ok(CynaString value) {
    CynaResultStringPathError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_PATH_INCOMPATIBLE_ROOTS;
    return out;
}

static CynaResultStringPathError cyna_std_path_result_err(CynaPathError err) {
    CynaResultStringPathError out;
    out.is_ok = 1;
    out.ok = cyna_string_make_static("", 0);
    out.err = (int32_t)err;
    return out;
}

static CynaPathRoot cyna_path_root(CynaString path) {
    CynaPathRoot root;
    const int64_t len = cyna_string_logical_len(path);
    root.kind = CYNA_PATH_ROOT_RELATIVE;
    root.end = 0;
    root.drive = 0;
    root.unsupported = 0;

#ifdef _WIN32
    if (len >= 4 && cyna_path_is_separator(path.ptr[0]) &&
        cyna_path_is_separator(path.ptr[1]) &&
        (path.ptr[2] == '?' || path.ptr[2] == '.') &&
        cyna_path_is_separator(path.ptr[3])) {
        root.unsupported = 1;
        return root;
    }
    if (len >= 2 && ((path.ptr[0] >= 'A' && path.ptr[0] <= 'Z') ||
                     (path.ptr[0] >= 'a' && path.ptr[0] <= 'z')) &&
        path.ptr[1] == ':') {
        root.drive = path.ptr[0];
        root.end = 2;
        if (len >= 3 && cyna_path_is_separator(path.ptr[2])) {
            root.kind = CYNA_PATH_ROOT_WINDOWS_DRIVE_ROOTED;
            root.end = 3;
        } else {
            root.kind = CYNA_PATH_ROOT_WINDOWS_DRIVE_RELATIVE;
        }
        return root;
    }
    if (len >= 2 && cyna_path_is_separator(path.ptr[0]) &&
        cyna_path_is_separator(path.ptr[1])) {
        int64_t index = 2;
        while (index < len && !cyna_path_is_separator(path.ptr[index])) index += 1;
        while (index < len && cyna_path_is_separator(path.ptr[index])) index += 1;
        while (index < len && !cyna_path_is_separator(path.ptr[index])) index += 1;
        root.kind = CYNA_PATH_ROOT_WINDOWS_UNC;
        root.end = index;
        return root;
    }
    if (len > 0 && cyna_path_is_separator(path.ptr[0])) {
        root.kind = CYNA_PATH_ROOT_WINDOWS_ROOTED;
        root.end = 1;
        return root;
    }
#else
    if (len > 0 && path.ptr[0] == '/') {
        int64_t index = 0;
        while (index < len && path.ptr[index] == '/') index += 1;
        root.kind = index == 2 ? CYNA_PATH_ROOT_UNIX_DOUBLE : CYNA_PATH_ROOT_UNIX;
        root.end = index == 2 ? 2 : 1;
    }
#endif
    if (root.kind == CYNA_PATH_ROOT_RELATIVE ||
        root.kind == CYNA_PATH_ROOT_WINDOWS_DRIVE_RELATIVE) {
        const int64_t suffix_len = len - root.end;
        if (suffix_len == 1 && path.ptr[root.end] == '.') {
            root.end = len;
        } else if (suffix_len == 2 && path.ptr[root.end] == '.' &&
                   cyna_path_is_separator(path.ptr[root.end + 1])) {
            root.end = len;
        }
    }
    return root;
}

static uint8_t cyna_path_roots_match(CynaString base, CynaString target, CynaPathRoot base_root, CynaPathRoot target_root) {
    if (base_root.kind != target_root.kind) return 0;
    if (base_root.kind == CYNA_PATH_ROOT_WINDOWS_DRIVE_ROOTED ||
        base_root.kind == CYNA_PATH_ROOT_WINDOWS_DRIVE_RELATIVE) {
        char base_drive = base_root.drive;
        char target_drive = target_root.drive;
        if (base_drive >= 'A' && base_drive <= 'Z') base_drive = (char)(base_drive - 'A' + 'a');
        if (target_drive >= 'A' && target_drive <= 'Z') target_drive = (char)(target_drive - 'A' + 'a');
        return base_drive == target_drive;
    }
    if (base_root.kind == CYNA_PATH_ROOT_WINDOWS_UNC) {
        return base_root.end == target_root.end &&
            memcmp(base.ptr, target.ptr, (size_t)base_root.end) == 0;
    }
    return 1;
}

static void cyna_path_component_iter_init(
    CynaPathComponentIter *iter,
    CynaString path,
    int64_t start
) {
    iter->text = path.ptr;
    iter->pos = start;
    iter->end = cyna_string_logical_len(path);
    while (iter->end > start && cyna_path_is_separator(iter->text[iter->end - 1])) {
        iter->end -= 1;
    }
    iter->component = NULL;
    iter->component_len = 0;
    iter->has_component = 0;
}

static uint8_t cyna_path_component_next(CynaPathComponentIter *iter) {
    while (iter->pos < iter->end && cyna_path_is_separator(iter->text[iter->pos])) {
        iter->pos += 1;
    }
    if (iter->pos >= iter->end) {
        iter->component = NULL;
        iter->component_len = 0;
        iter->has_component = 0;
        return 0;
    }
    const int64_t start = iter->pos;
    while (iter->pos < iter->end && !cyna_path_is_separator(iter->text[iter->pos])) {
        iter->pos += 1;
    }
    iter->component = iter->text + start;
    iter->component_len = iter->pos - start;
    iter->has_component = 1;
    return 1;
}

static uint8_t cyna_path_components_equal(
    const CynaPathComponentIter *left,
    const CynaPathComponentIter *right
) {
    return left->component_len == right->component_len &&
        memcmp(left->component, right->component, (size_t)left->component_len) == 0;
}

static int64_t cyna_path_leading_parents(CynaString path, int64_t start) {
    CynaPathComponentIter iter;
    cyna_path_component_iter_init(&iter, path, start);
    int64_t parents = 0;
    while (cyna_path_component_next(&iter) &&
           iter.component_len == 2 &&
           iter.component[0] == '.' &&
           iter.component[1] == '.') {
        parents += 1;
    }
    return parents;
}

CynaResultStringPathError cyna_std_path_relative(CynaString base, CynaString target) {
    CynaString base_path = cyna_std_path_normalize(base);
    CynaString target_path = cyna_std_path_normalize(target);
    CynaPathRoot base_root = cyna_path_root(base_path);
    CynaPathRoot target_root = cyna_path_root(target_path);
    if (base_root.unsupported || target_root.unsupported) {
        cyna_string_release(base_path);
        cyna_string_release(target_path);
        return cyna_std_path_result_err(CYNA_PATH_UNSUPPORTED_PATH);
    }
    if (!cyna_path_roots_match(base_path, target_path, base_root, target_root)) {
        cyna_string_release(base_path);
        cyna_string_release(target_path);
        return cyna_std_path_result_err(CYNA_PATH_INCOMPATIBLE_ROOTS);
    }

    if (base_root.kind == CYNA_PATH_ROOT_RELATIVE ||
        base_root.kind == CYNA_PATH_ROOT_WINDOWS_DRIVE_RELATIVE) {
        if (cyna_path_leading_parents(base_path, base_root.end) >
            cyna_path_leading_parents(target_path, target_root.end)) {
            cyna_string_release(base_path);
            cyna_string_release(target_path);
            return cyna_std_path_result_err(CYNA_PATH_INCOMPATIBLE_ROOTS);
        }
    }

    CynaPathComponentIter base_iter;
    CynaPathComponentIter target_iter;
    cyna_path_component_iter_init(&base_iter, base_path, base_root.end);
    cyna_path_component_iter_init(&target_iter, target_path, target_root.end);
    uint8_t has_base = cyna_path_component_next(&base_iter);
    uint8_t has_target = cyna_path_component_next(&target_iter);
    int64_t common_count = 0;
    while (has_base && has_target && cyna_path_components_equal(&base_iter, &target_iter)) {
        common_count += 1;
        has_base = cyna_path_component_next(&base_iter);
        has_target = cyna_path_component_next(&target_iter);
    }

    CynaPathComponentIter remaining_target = target_iter;
    int64_t target_bytes = 0;
    int64_t target_remaining = 0;
    uint8_t has_remaining_target = has_target;
    while (has_remaining_target) {
        target_remaining += 1;
        target_bytes += remaining_target.component_len;
        has_remaining_target = cyna_path_component_next(&remaining_target);
    }
    CynaPathComponentIter remaining_base = base_iter;
    int64_t base_remaining = 0;
    uint8_t has_remaining_base = has_base;
    while (has_remaining_base) {
        base_remaining += 1;
        has_remaining_base = cyna_path_component_next(&remaining_base);
    }

    if (base_remaining == 0 && target_remaining == 0) {
        cyna_string_release(base_path);
        cyna_string_release(target_path);
        return cyna_std_path_result_ok(cyna_path_copy(".", 1));
    }

    int64_t output_len = target_bytes;
    if (base_remaining > 0) output_len += base_remaining * 3 - 1;
    if (target_remaining > 0) {
        if (base_remaining > 0) output_len += 1;
        output_len += target_remaining - 1;
    }
    const uint8_t target_trailing =
        cyna_string_logical_len(target_path) > 0 &&
        cyna_path_is_separator(target_path.ptr[cyna_string_logical_len(target_path) - 1]);
    if (target_trailing) output_len += 1;

    CynaString output = cyna_runtime_string_new_uninit(output_len);
    char *dst = (char *)output.ptr;
    int64_t written = 0;
    int64_t parents = 0;
    while (parents < base_remaining) {
        if (written > 0) cyna_path_append_separator(dst, &written);
        dst[written++] = '.';
        dst[written++] = '.';
        parents += 1;
    }
    if (target_remaining > 0) {
        CynaPathComponentIter output_target;
        cyna_path_component_iter_init(&output_target, target_path, target_root.end);
        int64_t skipped = 0;
        while (skipped < common_count) {
            const uint8_t present = cyna_path_component_next(&output_target);
            if (!present) break;
            skipped += 1;
        }
        while (cyna_path_component_next(&output_target)) {
            if (written > 0) cyna_path_append_separator(dst, &written);
            memcpy(dst + written, output_target.component, (size_t)output_target.component_len);
            written += output_target.component_len;
        }
    }
    if (target_trailing && written > 0 && !cyna_path_is_separator(dst[written - 1])) {
        cyna_path_append_separator(dst, &written);
    }

    cyna_string_release(base_path);
    cyna_string_release(target_path);
    return cyna_std_path_result_ok(output);
}

uint8_t cyna_std_path_is_absolute(CynaString path) {
    const int64_t len = cyna_string_logical_len(path);
    const uint8_t result = cyna_path_is_absolute_bytes(path.ptr, len);
    cyna_string_release(path);
    return result;
}

CynaString cyna_std_path_basename(CynaString path) {
    const char *ptr = path.ptr;
    int64_t len = cyna_trim_trailing_slashes(ptr, cyna_string_logical_len(path));
    if (len == 0) {
        cyna_string_release(path);
        return cyna_path_copy("", 0);
    }
    if (len == cyna_path_root_length(ptr, len) && len > 0) {
        CynaString out = cyna_path_copy(ptr, len);
        cyna_string_release(path);
        return out;
    }

    int64_t start = cyna_basename_start(ptr, len);
    CynaString out = cyna_path_copy(ptr + start, len - start);
    cyna_string_release(path);
    return out;
}

CynaString cyna_std_path_dirname(CynaString path) {
    const char *ptr = path.ptr;
    int64_t len = cyna_trim_trailing_slashes(ptr, cyna_string_logical_len(path));
    if (len == 0) {
        cyna_string_release(path);
        return cyna_path_copy(".", 1);
    }
    if (len == cyna_path_root_length(ptr, len) && len > 0) {
        CynaString out = cyna_path_copy(ptr, len);
        cyna_string_release(path);
        return out;
    }

    int64_t slash = len;
    while (slash > 0 && !cyna_path_is_separator(ptr[slash - 1])) slash -= 1;
    if (slash == 0) {
        cyna_string_release(path);
        return cyna_path_copy(".", 1);
    }

    int64_t dir_len = cyna_trim_trailing_slashes(ptr, slash - 1);
    const int64_t root_len = cyna_path_root_length(ptr, len);
    if (dir_len < root_len) dir_len = root_len;
    if (dir_len == 0 && cyna_path_is_separator(ptr[0])) dir_len = 1;
    if (dir_len == 0) {
        cyna_string_release(path);
        return cyna_path_copy(".", 1);
    }
    CynaString out = cyna_path_copy(ptr, dir_len);
    cyna_string_release(path);
    return out;
}

CynaOptionalString cyna_std_path_extension(CynaString path) {
    const char *ptr = path.ptr;
    const int64_t len = cyna_trim_trailing_slashes(ptr, cyna_string_logical_len(path));
    const int64_t start = cyna_basename_start(ptr, len);
    const int64_t dot = cyna_extension_dot(ptr, start, len);
    if (dot < 0) {
        cyna_string_release(path);
        return (CynaOptionalString){ .is_some = 0, .value = cyna_string_make_static("", 0) };
    }

    CynaString out = cyna_path_copy(ptr + dot + 1, len - dot - 1);
    cyna_string_release(path);
    return (CynaOptionalString){ .is_some = 1, .value = out };
}

CynaString cyna_std_path_stem(CynaString path) {
    const char *ptr = path.ptr;
    const int64_t len = cyna_trim_trailing_slashes(ptr, cyna_string_logical_len(path));
    if (len == 0) {
        cyna_string_release(path);
        return cyna_path_copy("", 0);
    }
    if (len == cyna_path_root_length(ptr, len) && len > 0) {
        CynaString out = cyna_path_copy(ptr, len);
        cyna_string_release(path);
        return out;
    }

    const int64_t start = cyna_basename_start(ptr, len);
    int64_t end = len;
    const int64_t dot = cyna_extension_dot(ptr, start, len);
    if (dot >= 0) end = dot;

    CynaString out = cyna_path_copy(ptr + start, end - start);
    cyna_string_release(path);
    return out;
}

CynaString cyna_std_path_join(CynaStringSlice parts) {
    int64_t start = -1;
    for (int64_t i = 0; i < parts.len; i += 1) {
        CynaString part = parts.ptr[i];
        const int64_t len = cyna_string_logical_len(part);
        if (len == 0) continue;
        if (cyna_path_is_absolute_bytes(part.ptr, len) || start < 0) start = i;
    }
    if (start < 0) return cyna_path_copy("", 0);

    int64_t total = 0;
    uint8_t have_output = 0;
    uint8_t output_ends_slash = 0;
    for (int64_t i = start; i < parts.len; i += 1) {
        CynaString part = parts.ptr[i];
        int64_t part_len = cyna_string_logical_len(part);
        if (part_len == 0) continue;
        int64_t part_start = 0;
        if (i != start) part_start = cyna_skip_leading_slashes(part.ptr, part_len);
        part_len -= part_start;
        if (part_len == 0) continue;
        part_len = cyna_trim_trailing_slashes(part.ptr + part_start, part_len);

        if (have_output && !output_ends_slash) total += 1;
        total += part_len;
        have_output = 1;
        output_ends_slash = cyna_path_is_separator(part.ptr[part_start + part_len - 1]);
    }
    if (!have_output) return cyna_path_copy("", 0);

    CynaString out = cyna_runtime_string_new_uninit(total);
    char *dst = (char *)out.ptr;
    int64_t written = 0;
    output_ends_slash = 0;
    have_output = 0;
    for (int64_t i = start; i < parts.len; i += 1) {
        CynaString part = parts.ptr[i];
        int64_t part_len = cyna_string_logical_len(part);
        if (part_len == 0) continue;
        int64_t part_start = 0;
        if (i != start) part_start = cyna_skip_leading_slashes(part.ptr, part_len);
        part_len -= part_start;
        if (part_len == 0) continue;
        part_len = cyna_trim_trailing_slashes(part.ptr + part_start, part_len);

        if (have_output && !output_ends_slash) dst[written++] = '/';
        memcpy(dst + written, part.ptr + part_start, (size_t)part_len);
        written += part_len;
        have_output = 1;
        output_ends_slash = cyna_path_is_separator(dst[written - 1]);
    }
    return out;
}
