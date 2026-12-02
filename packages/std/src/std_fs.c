#ifndef _WIN32
#define _DEFAULT_SOURCE 1
#endif
#include "../../../src/runtime/cyna.h"
#ifndef _WIN32
#include <dirent.h>
#include <unistd.h>
#else
#include <direct.h>
#include <fcntl.h>
#include <io.h>
#include <windows.h>
#endif
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

typedef enum {
    CYNA_FS_NOT_FOUND = 0,
    CYNA_FS_PERMISSION_DENIED = 1,
    CYNA_FS_ALREADY_EXISTS = 2,
    CYNA_FS_INVALID_PATH = 3,
    CYNA_FS_IO_ERROR = 4,
    CYNA_FS_INVALID_MODE = 5,
    CYNA_FS_INVALID_UTF8 = 6,
    CYNA_FS_CROSS_DEVICE = 7,
    CYNA_FS_UNSUPPORTED = 8,
    CYNA_FS_IS_DIRECTORY = 9,
    CYNA_FS_NOT_REGULAR_FILE = 10,
    CYNA_FS_NOT_DIRECTORY = 11,
    CYNA_FS_TOO_MANY_SYMLINKS = 12,
} CynaFsError;

typedef struct {
    CynaString name;
    int32_t kind;
} CynaRawDirEntry;

typedef struct {
    CynaString path;
    int32_t kind;
    size_t depth;
} CynaRawWalkEntry;

typedef struct {
    uint8_t is_ok;
    CynaString ok;
    int32_t err;
} CynaResultStringFsError;

typedef struct {
    uint8_t is_ok;
    uint8_t ok;
    int32_t err;
} CynaResultVoidFsError;

typedef struct {
    uint8_t is_ok;
    uint64_t ok;
    int32_t err;
} CynaResultU64FsError;

typedef struct {
    int32_t kind;
    uint8_t has_size;
    uint64_t size;
    uint8_t has_modified;
    int64_t modified_ns;
    int32_t permissions_kind;
    uint32_t unix_mode;
    uint8_t windows_readonly;
} CynaRawMetadata;

typedef struct {
    uint8_t is_ok;
    CynaRawMetadata ok;
    int32_t err;
} CynaResultRawMetadataFsError;

typedef struct {
    uint8_t is_ok;
    void *ok;
    int32_t err;
} CynaResultListFsError;

typedef struct {
    uint8_t is_ok;
    size_t ok;
    int32_t err;
} CynaResultHandleFsError;

typedef struct {
    uint8_t is_ok;
    size_t ok;
    int32_t err;
} CynaResultSizeIoError;

typedef struct {
    uint8_t is_ok;
    uint8_t ok;
    int32_t err;
} CynaResultVoidIoError;

typedef struct {
    uint8_t is_ok;
    void *ok;
    int32_t err;
} CynaResultBytesFsError;

typedef struct {
    uint8_t is_some;
    CynaRawDirEntry value;
} CynaOptionalRawDirEntry;

typedef struct {
    uint8_t is_ok;
    CynaOptionalRawDirEntry ok;
    int32_t err;
} CynaResultOptionalRawDirEntryFsError;

typedef struct {
    uint8_t is_some;
    CynaRawWalkEntry value;
} CynaOptionalRawWalkEntry;

typedef struct {
    uint8_t is_ok;
    CynaOptionalRawWalkEntry ok;
    int32_t err;
} CynaResultOptionalRawWalkEntryFsError;

static CynaFsError cyna_map_fs_errno(int err) {
    switch (err) {
        case ENOENT: return CYNA_FS_NOT_FOUND;
        case EACCES:
        case EPERM: return CYNA_FS_PERMISSION_DENIED;
        case EEXIST: return CYNA_FS_ALREADY_EXISTS;
        case EXDEV: return CYNA_FS_CROSS_DEVICE;
        case ELOOP: return CYNA_FS_TOO_MANY_SYMLINKS;
        case ENOTDIR: return CYNA_FS_NOT_DIRECTORY;
        case ENAMETOOLONG:
        case EINVAL: return CYNA_FS_INVALID_PATH;
        default: return CYNA_FS_IO_ERROR;
    }
}

#ifdef _WIN32
static CynaFsError cyna_map_fs_win_error(DWORD err) {
    switch (err) {
        case ERROR_FILE_NOT_FOUND:
        case ERROR_PATH_NOT_FOUND: return CYNA_FS_NOT_FOUND;
        case ERROR_ACCESS_DENIED:
        case ERROR_SHARING_VIOLATION: return CYNA_FS_PERMISSION_DENIED;
        case ERROR_ALREADY_EXISTS:
        case ERROR_FILE_EXISTS: return CYNA_FS_ALREADY_EXISTS;
        case ERROR_DIRECTORY: return CYNA_FS_NOT_DIRECTORY;
        case ERROR_NOT_SAME_DEVICE: return CYNA_FS_CROSS_DEVICE;
        case ERROR_INVALID_NAME:
        case ERROR_BAD_PATHNAME: return CYNA_FS_INVALID_PATH;
        default: return CYNA_FS_IO_ERROR;
    }
}

static wchar_t *cyna_fs_utf16_path(CynaString path) {
    const int64_t len = cyna_string_logical_len(path);
    if (len <= 0 || len > INT_MAX || memchr(path.ptr, 0, (size_t)len) != NULL) return NULL;
    const int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path.ptr, (int)len, NULL, 0);
    if (count <= 0) return NULL;
    wchar_t *out = (wchar_t *)malloc(((size_t)count + 1u) * sizeof(wchar_t));
    if (out == NULL) return NULL;
    if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path.ptr, (int)len, out, count) != count) {
        free(out);
        return NULL;
    }
    out[count] = L'\0';
    return out;
}

static uint8_t cyna_std_fs_same_windows_file(HANDLE left, HANDLE right) {
    BY_HANDLE_FILE_INFORMATION left_info;
    BY_HANDLE_FILE_INFORMATION right_info;
    if (!GetFileInformationByHandle(left, &left_info) ||
        !GetFileInformationByHandle(right, &right_info)) {
        return 0;
    }
    return left_info.dwVolumeSerialNumber == right_info.dwVolumeSerialNumber &&
        left_info.nFileIndexHigh == right_info.nFileIndexHigh &&
        left_info.nFileIndexLow == right_info.nFileIndexLow;
}

static wchar_t *cyna_std_fs_ordinary_windows_path(const wchar_t *path) {
    const size_t len = wcslen(path);
    const wchar_t unc_prefix[] = L"\\\\?\\UNC\\";
    const wchar_t extended_prefix[] = L"\\\\?\\";
    const size_t unc_prefix_len = sizeof(unc_prefix) / sizeof(wchar_t) - 1u;
    const size_t extended_prefix_len = sizeof(extended_prefix) / sizeof(wchar_t) - 1u;
    const wchar_t *suffix;
    size_t prefix_len;
    if (len >= unc_prefix_len && wcsncmp(path, unc_prefix, unc_prefix_len) == 0) {
        suffix = path + unc_prefix_len;
        prefix_len = 2u;
    } else if (len >= extended_prefix_len &&
               wcsncmp(path, extended_prefix, extended_prefix_len) == 0) {
        suffix = path + extended_prefix_len;
        prefix_len = 0u;
    } else {
        return NULL;
    }

    const size_t suffix_len = wcslen(suffix);
    wchar_t *ordinary = (wchar_t *)cyna_runtime_tracked_alloc_site(
        (prefix_len + suffix_len + 1u) * sizeof(wchar_t),
        __FILE__,
        __LINE__,
        "std.fs.canonicalize.windows_ordinary"
    );
    if (ordinary == NULL) return NULL;
    if (prefix_len == 2u) {
        ordinary[0] = L'\\';
        ordinary[1] = L'\\';
    }
    memcpy(ordinary + prefix_len, suffix, (suffix_len + 1u) * sizeof(wchar_t));
    return ordinary;
}

static CynaString cyna_std_fs_windows_path_string(const wchar_t *path) {
    const int wide_len = (int)wcslen(path);
    const int byte_len = WideCharToMultiByte(
        CP_UTF8,
        WC_ERR_INVALID_CHARS,
        path,
        wide_len,
        NULL,
        0,
        NULL,
        NULL
    );
    if (byte_len <= 0) return cyna_string_make_static("", 0);
    CynaString out = cyna_runtime_string_new_uninit(byte_len);
    if (WideCharToMultiByte(
            CP_UTF8,
            WC_ERR_INVALID_CHARS,
            path,
            wide_len,
            (char *)out.ptr,
            byte_len,
            NULL,
            NULL
        ) != byte_len) {
        cyna_string_release(out);
        return cyna_string_make_static("", 0);
    }
    return out;
}
#endif

static char *cyna_path_buf(CynaString path) {
    const int64_t len = cyna_string_logical_len(path);
    char *buf = (char *)cyna_runtime_tracked_alloc_site((size_t)len + 1u, __FILE__, __LINE__, "std.fs.path_buf");
    if (buf == NULL) return NULL;
    memcpy(buf, path.ptr, (size_t)len);
    buf[len] = '\0';
    return buf;
}

static CynaResultVoidFsError cyna_std_fs_result_void_ok(void);
static CynaResultVoidFsError cyna_std_fs_result_void_err(CynaFsError err);

CynaResultVoidFsError cyna_std_fs_remove_file_raw(CynaString path) {
    const int64_t len = cyna_string_logical_len(path);
    if (len <= 0 || memchr(path.ptr, 0, (size_t)len) != NULL) {
        return cyna_std_fs_result_void_err(CYNA_FS_INVALID_PATH);
    }
#ifdef _WIN32
    wchar_t *buffer = cyna_fs_utf16_path(path);
    if (buffer == NULL) return cyna_std_fs_result_void_err(CYNA_FS_INVALID_PATH);
    const BOOL removed = DeleteFileW(buffer);
    const DWORD win_err = removed ? ERROR_SUCCESS : GetLastError();
    free(buffer);
    if (!removed) return cyna_std_fs_result_void_err(cyna_map_fs_win_error(win_err));
#else
    char *buffer = cyna_path_buf(path);
    if (buffer == NULL) return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
    const int removed = unlink(buffer);
    const int unlink_errno = removed == 0 ? 0 : errno;
    cyna_runtime_tracked_free(buffer);
    if (removed != 0) return cyna_std_fs_result_void_err(cyna_map_fs_errno(unlink_errno));
#endif
    return cyna_std_fs_result_void_ok();
}

CynaResultVoidFsError cyna_std_fs_rename_raw(CynaString from, CynaString to) {
    const int64_t from_len = cyna_string_logical_len(from);
    const int64_t to_len = cyna_string_logical_len(to);
    if (from_len <= 0 || to_len <= 0 ||
        memchr(from.ptr, 0, (size_t)from_len) != NULL ||
        memchr(to.ptr, 0, (size_t)to_len) != NULL) {
        return cyna_std_fs_result_void_err(CYNA_FS_INVALID_PATH);
    }
#ifdef _WIN32
    wchar_t *source = cyna_fs_utf16_path(from);
    wchar_t *destination = cyna_fs_utf16_path(to);
    if (source == NULL || destination == NULL) {
        free(source);
        free(destination);
        return cyna_std_fs_result_void_err(CYNA_FS_INVALID_PATH);
    }
    const DWORD source_attrs = GetFileAttributesW(source);
    if (source_attrs == INVALID_FILE_ATTRIBUTES) {
        const CynaFsError err = cyna_map_fs_win_error(GetLastError());
        free(source);
        free(destination);
        return cyna_std_fs_result_void_err(err);
    }
    const DWORD dest_attrs = GetFileAttributesW(destination);
    if (dest_attrs != INVALID_FILE_ATTRIBUTES &&
        (dest_attrs & FILE_ATTRIBUTE_DIRECTORY) != 0 &&
        (dest_attrs & FILE_ATTRIBUTE_REPARSE_POINT) == 0) {
        free(source);
        free(destination);
        return cyna_std_fs_result_void_err(CYNA_FS_ALREADY_EXISTS);
    }
    const DWORD flags = (source_attrs & FILE_ATTRIBUTE_DIRECTORY) != 0 &&
        (source_attrs & FILE_ATTRIBUTE_REPARSE_POINT) == 0
        ? 0 : MOVEFILE_REPLACE_EXISTING;
    const BOOL moved = MoveFileExW(source, destination, flags);
    const DWORD win_err = moved ? ERROR_SUCCESS : GetLastError();
    free(source);
    free(destination);
    if (!moved) return cyna_std_fs_result_void_err(cyna_map_fs_win_error(win_err));
#else
    char *source = cyna_path_buf(from);
    char *destination = cyna_path_buf(to);
    if (source == NULL || destination == NULL) {
        cyna_runtime_tracked_free(source);
        cyna_runtime_tracked_free(destination);
        return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
    }
    struct stat source_stat;
    if (lstat(source, &source_stat) != 0) {
        const CynaFsError err = cyna_map_fs_errno(errno);
        cyna_runtime_tracked_free(source);
        cyna_runtime_tracked_free(destination);
        return cyna_std_fs_result_void_err(err);
    }
    struct stat dest_stat;
    if (lstat(destination, &dest_stat) == 0) {
        if (S_ISDIR(dest_stat.st_mode)) {
            cyna_runtime_tracked_free(source);
            cyna_runtime_tracked_free(destination);
            return cyna_std_fs_result_void_err(CYNA_FS_ALREADY_EXISTS);
        }
    } else if (errno != ENOENT) {
        const CynaFsError err = cyna_map_fs_errno(errno);
        cyna_runtime_tracked_free(source);
        cyna_runtime_tracked_free(destination);
        return cyna_std_fs_result_void_err(err);
    }
    const int moved = rename(source, destination);
    const int rename_errno = moved == 0 ? 0 : errno;
    cyna_runtime_tracked_free(source);
    cyna_runtime_tracked_free(destination);
    if (moved != 0) return cyna_std_fs_result_void_err(cyna_map_fs_errno(rename_errno));
#endif
    return cyna_std_fs_result_void_ok();
}

static CynaString cyna_copy_bytes_as_string(const char *ptr, int64_t len) {
    return cyna_runtime_string_from_host_lossy(ptr, len);
}

static CynaDense *cyna_new_bytes_dense(int64_t len) {
    CynaDense *dense = (CynaDense *)cyna_runtime_tracked_alloc_site(sizeof(CynaDense), __FILE__, __LINE__, "std.fs.bytes.dense");
    if (dense == NULL) return NULL;
    dense->elem_desc = &cyna_desc_u8;
    dense->len = len;
    dense->cap = len;
    dense->data = NULL;
    if (len != 0) {
        dense->data = (unsigned char *)cyna_runtime_tracked_alloc_site((size_t)len, __FILE__, __LINE__, "std.fs.bytes.data");
        if (dense->data == NULL) {
            cyna_runtime_tracked_free(dense);
            return NULL;
        }
    }
    return dense;
}

static void cyna_dense_reserve_bytes(CynaDense *dense, int64_t want) {
    if (dense->cap >= want) return;
    int64_t next = dense->cap == 0 ? 4 : dense->cap;
    const int64_t elem_size = dense->elem_desc->size;
    while (next < want) next *= 2;
    dense->data = (unsigned char *)cyna_runtime_tracked_realloc_site(dense->data, (size_t)(next * elem_size), __FILE__, __LINE__, "std.fs.dense.grow");
    if (dense->data == NULL) abort();
    dense->cap = next;
}

static CynaResultStringFsError cyna_std_fs_result_string_ok(CynaString value) {
    CynaResultStringFsError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultStringFsError cyna_std_fs_result_string_err(CynaFsError err) {
    CynaResultStringFsError out;
    out.is_ok = 1;
    out.ok.ptr = NULL;
    out.ok.len = 0;
    out.err = (int32_t)err;
    return out;
}

CynaResultStringFsError cyna_std_fs_canonicalize(CynaString path) {
    const int64_t input_len = cyna_string_logical_len(path);
    if (input_len <= 0 || memchr(path.ptr, 0, (size_t)input_len) != NULL) {
        cyna_string_release(path);
        return cyna_std_fs_result_string_err(CYNA_FS_INVALID_PATH);
    }
#ifdef _WIN32
    wchar_t *input_path = cyna_fs_utf16_path(path);
    cyna_string_release(path);
    if (input_path == NULL) {
        return cyna_std_fs_result_string_err(CYNA_FS_INVALID_PATH);
    }
    HANDLE handle = CreateFileW(
        input_path,
        FILE_READ_ATTRIBUTES,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
        NULL,
        OPEN_EXISTING,
        FILE_FLAG_BACKUP_SEMANTICS,
        NULL
    );
    const DWORD open_error = handle == INVALID_HANDLE_VALUE ? GetLastError() : ERROR_SUCCESS;
    free(input_path);
    if (handle == INVALID_HANDLE_VALUE) {
        return cyna_std_fs_result_string_err(cyna_map_fs_win_error(open_error));
    }

    DWORD capacity = 256;
    wchar_t *resolved = NULL;
    while (1) {
        resolved = (wchar_t *)cyna_runtime_tracked_alloc_site(
            (size_t)capacity * sizeof(wchar_t),
            __FILE__,
            __LINE__,
            "std.fs.canonicalize.windows"
        );
        if (resolved == NULL) {
            CloseHandle(handle);
            return cyna_std_fs_result_string_err(CYNA_FS_IO_ERROR);
        }
        const DWORD used = GetFinalPathNameByHandleW(
            handle,
            resolved,
            capacity,
            FILE_NAME_NORMALIZED | VOLUME_NAME_DOS
        );
        if (used == 0) {
            const CynaFsError err = cyna_map_fs_win_error(GetLastError());
            cyna_runtime_tracked_free(resolved);
            CloseHandle(handle);
            return cyna_std_fs_result_string_err(err);
        }
        if (used < capacity) break;
        cyna_runtime_tracked_free(resolved);
        resolved = NULL;
        capacity = used + 1u;
    }

    const wchar_t *chosen = resolved;
    wchar_t *ordinary = cyna_std_fs_ordinary_windows_path(resolved);
    if (ordinary != NULL) {
        HANDLE ordinary_handle = CreateFileW(
            ordinary,
            FILE_READ_ATTRIBUTES,
            FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
            NULL,
            OPEN_EXISTING,
            FILE_FLAG_BACKUP_SEMANTICS,
            NULL
        );
        if (ordinary_handle != INVALID_HANDLE_VALUE) {
            if (cyna_std_fs_same_windows_file(handle, ordinary_handle)) {
                chosen = ordinary;
            }
            CloseHandle(ordinary_handle);
        }
    }

    CynaString output = cyna_std_fs_windows_path_string(chosen);
    if (ordinary != NULL) cyna_runtime_tracked_free(ordinary);
    cyna_runtime_tracked_free(resolved);
    CloseHandle(handle);
    if (cyna_string_logical_len(output) == 0) {
        cyna_string_release(output);
        return cyna_std_fs_result_string_err(CYNA_FS_INVALID_PATH);
    }
    return cyna_std_fs_result_string_ok(output);
#else
    char *input_path = cyna_path_buf(path);
    cyna_string_release(path);
    if (input_path == NULL) {
        return cyna_std_fs_result_string_err(CYNA_FS_IO_ERROR);
    }
    char resolved[PATH_MAX];
    if (realpath(input_path, resolved) == NULL) {
        const CynaFsError err = cyna_map_fs_errno(errno);
        cyna_runtime_tracked_free(input_path);
        return cyna_std_fs_result_string_err(err);
    }
    cyna_runtime_tracked_free(input_path);
    const size_t resolved_len = strlen(resolved);
    if (!cyna_runtime_utf8_valid((const unsigned char *)resolved, resolved_len)) {
        return cyna_std_fs_result_string_err(CYNA_FS_INVALID_PATH);
    }
    CynaString output = cyna_runtime_string_new_uninit((int64_t)resolved_len);
    if (resolved_len != 0) {
        memcpy((char *)output.ptr, resolved, resolved_len);
    }
    return cyna_std_fs_result_string_ok(output);
#endif
}

static CynaResultVoidFsError cyna_std_fs_result_void_ok(void) {
    CynaResultVoidFsError out;
    out.is_ok = 0;
    out.ok = 0;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultVoidFsError cyna_std_fs_result_void_err(CynaFsError err) {
    CynaResultVoidFsError out;
    out.is_ok = 1;
    out.ok = 0;
    out.err = (int32_t)err;
    return out;
}

static CynaResultU64FsError cyna_std_fs_result_u64_ok(uint64_t value) {
    CynaResultU64FsError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultU64FsError cyna_std_fs_result_u64_err(CynaFsError err) {
    CynaResultU64FsError out;
    out.is_ok = 1;
    out.ok = 0;
    out.err = (int32_t)err;
    return out;
}

static CynaResultRawMetadataFsError cyna_std_fs_result_metadata_ok(CynaRawMetadata value) {
    CynaResultRawMetadataFsError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultRawMetadataFsError cyna_std_fs_result_metadata_err(CynaFsError err) {
    CynaResultRawMetadataFsError out;
    out.is_ok = 1;
    out.ok.kind = 3;
    out.ok.has_size = 0;
    out.ok.size = 0;
    out.ok.has_modified = 0;
    out.ok.modified_ns = 0;
    out.ok.permissions_kind = 0;
    out.ok.unix_mode = 0;
    out.ok.windows_readonly = 0;
    out.err = (int32_t)err;
    return out;
}

static void cyna_std_fs_set_modified_seconds(CynaRawMetadata *metadata, int64_t seconds, int64_t nanoseconds) {
    if (nanoseconds < 0 || nanoseconds >= 1000000000LL) {
        metadata->has_modified = 0;
        return;
    }
    if (seconds > INT64_MAX / 1000000000LL || seconds < INT64_MIN / 1000000000LL) {
        metadata->has_modified = 0;
        return;
    }
    const int64_t whole = seconds * 1000000000LL;
    if (whole > INT64_MAX - nanoseconds) {
        metadata->has_modified = 0;
        return;
    }
    metadata->has_modified = 1;
    metadata->modified_ns = whole + nanoseconds;
}

#ifdef _WIN32
static void cyna_std_fs_set_modified_filetime(CynaRawMetadata *metadata, FILETIME value) {
    const uint64_t ticks = ((uint64_t)value.dwHighDateTime << 32) | value.dwLowDateTime;
    const uint64_t unix_epoch_ticks = 116444736000000000ULL;
    if (ticks >= unix_epoch_ticks) {
        const uint64_t elapsed = ticks - unix_epoch_ticks;
        cyna_std_fs_set_modified_seconds(
            metadata,
            (int64_t)(elapsed / 10000000ULL),
            (int64_t)((elapsed % 10000000ULL) * 100ULL));
        return;
    }
    int64_t seconds = -(int64_t)((unix_epoch_ticks - ticks) / 10000000ULL);
    int64_t remainder = -(int64_t)((unix_epoch_ticks - ticks) % 10000000ULL);
    if (remainder < 0) {
        seconds -= 1;
        remainder += 10000000LL;
    }
    cyna_std_fs_set_modified_seconds(metadata, seconds, remainder * 100LL);
}

static CynaFsError cyna_std_fs_metadata_from_win_info(
    const BY_HANDLE_FILE_INFORMATION *info,
    bool report_reparse_as_link,
    CynaRawMetadata *metadata) {
    *metadata = (CynaRawMetadata){
        .kind = 3,
        .has_size = 0,
        .size = 0,
        .has_modified = 0,
        .modified_ns = 0,
        .permissions_kind = 1,
        .unix_mode = 0,
        .windows_readonly = (info->dwFileAttributes & FILE_ATTRIBUTE_READONLY) != 0,
    };
    if (report_reparse_as_link && (info->dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
        metadata->kind = 2;
    } else if ((info->dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
        metadata->kind = 1;
    } else {
        metadata->kind = 0;
        metadata->has_size = 1;
        metadata->size = ((uint64_t)info->nFileSizeHigh << 32) | info->nFileSizeLow;
    }
    cyna_std_fs_set_modified_filetime(metadata, info->ftLastWriteTime);
    return CYNA_FS_NOT_FOUND;
}

static CynaResultRawMetadataFsError cyna_std_fs_metadata_windows(CynaString path, bool follow_symlinks) {
    wchar_t *buffer = cyna_fs_utf16_path(path);
    if (buffer == NULL) return cyna_std_fs_result_metadata_err(CYNA_FS_INVALID_PATH);
    DWORD flags = FILE_FLAG_BACKUP_SEMANTICS;
    if (!follow_symlinks) flags |= FILE_FLAG_OPEN_REPARSE_POINT;
    HANDLE handle = CreateFileW(
        buffer,
        FILE_READ_ATTRIBUTES,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
        NULL,
        OPEN_EXISTING,
        flags,
        NULL);
    const DWORD open_error = handle == INVALID_HANDLE_VALUE ? GetLastError() : ERROR_SUCCESS;
    free(buffer);
    if (handle == INVALID_HANDLE_VALUE) {
        return cyna_std_fs_result_metadata_err(cyna_map_fs_win_error(open_error));
    }
    BY_HANDLE_FILE_INFORMATION info;
    const BOOL got_info = GetFileInformationByHandle(handle, &info);
    const DWORD info_error = got_info ? ERROR_SUCCESS : GetLastError();
    CloseHandle(handle);
    if (!got_info) return cyna_std_fs_result_metadata_err(cyna_map_fs_win_error(info_error));
    CynaRawMetadata metadata;
    const CynaFsError err = cyna_std_fs_metadata_from_win_info(&info, !follow_symlinks, &metadata);
    if (err != CYNA_FS_NOT_FOUND) return cyna_std_fs_result_metadata_err(err);
    return cyna_std_fs_result_metadata_ok(metadata);
}
#else
static CynaResultRawMetadataFsError cyna_std_fs_metadata_from_stat(const struct stat *status) {
    CynaRawMetadata metadata = {
        .kind = 3,
        .has_size = 0,
        .size = 0,
        .has_modified = 0,
        .modified_ns = 0,
        .permissions_kind = 0,
        .unix_mode = (uint32_t)(status->st_mode & 07777),
        .windows_readonly = 0,
    };
    if (S_ISREG(status->st_mode)) {
        metadata.kind = 0;
        metadata.has_size = 1;
        metadata.size = status->st_size < 0 ? 0 : (uint64_t)status->st_size;
    } else if (S_ISDIR(status->st_mode)) {
        metadata.kind = 1;
    } else if (S_ISLNK(status->st_mode)) {
        metadata.kind = 2;
    }
#if defined(__APPLE__)
    const struct timespec modified = status->st_mtimespec;
#else
    const struct timespec modified = status->st_mtim;
#endif
    cyna_std_fs_set_modified_seconds(&metadata, (int64_t)modified.tv_sec, (int64_t)modified.tv_nsec);
    return cyna_std_fs_result_metadata_ok(metadata);
}
#endif

CynaResultRawMetadataFsError cyna_std_fs_metadata_raw(CynaString path, bool follow_symlinks) {
    const int64_t len = cyna_string_logical_len(path);
    if (len <= 0 || memchr(path.ptr, 0, (size_t)len) != NULL) {
        return cyna_std_fs_result_metadata_err(CYNA_FS_INVALID_PATH);
    }
#ifdef _WIN32
    return cyna_std_fs_metadata_windows(path, follow_symlinks);
#else
    char *buffer = cyna_path_buf(path);
    if (buffer == NULL) return cyna_std_fs_result_metadata_err(CYNA_FS_IO_ERROR);
    struct stat status;
    const int queried = follow_symlinks ? stat(buffer, &status) : lstat(buffer, &status);
    const int query_errno = queried == 0 ? 0 : errno;
    cyna_runtime_tracked_free(buffer);
    if (queried != 0) return cyna_std_fs_result_metadata_err(cyna_map_fs_errno(query_errno));
    return cyna_std_fs_metadata_from_stat(&status);
#endif
}

CynaResultRawMetadataFsError cyna_std_fs_file_metadata_raw(size_t handle) {
    FILE *file = (FILE *)(uintptr_t)handle;
    if (file == NULL) return cyna_std_fs_result_metadata_err(CYNA_FS_IO_ERROR);
#ifdef _WIN32
    const intptr_t raw_handle = _get_osfhandle(_fileno(file));
    if (raw_handle == -1) return cyna_std_fs_result_metadata_err(CYNA_FS_IO_ERROR);
    BY_HANDLE_FILE_INFORMATION info;
    if (!GetFileInformationByHandle((HANDLE)raw_handle, &info)) {
        return cyna_std_fs_result_metadata_err(cyna_map_fs_win_error(GetLastError()));
    }
    CynaRawMetadata metadata;
    const CynaFsError err = cyna_std_fs_metadata_from_win_info(&info, 0, &metadata);
    if (err != CYNA_FS_NOT_FOUND) return cyna_std_fs_result_metadata_err(err);
    return cyna_std_fs_result_metadata_ok(metadata);
#else
    struct stat status;
    if (fstat(fileno(file), &status) != 0) {
        return cyna_std_fs_result_metadata_err(cyna_map_fs_errno(errno));
    }
    return cyna_std_fs_metadata_from_stat(&status);
#endif
}

CynaResultVoidFsError cyna_std_fs_set_permissions_raw(
    CynaString path,
    int32_t permissions_kind,
    uint32_t unix_mode,
    bool windows_readonly) {
    const int64_t len = cyna_string_logical_len(path);
    if (len <= 0 || memchr(path.ptr, 0, (size_t)len) != NULL) {
        return cyna_std_fs_result_void_err(CYNA_FS_INVALID_PATH);
    }
#ifdef _WIN32
    if (permissions_kind != 1) return cyna_std_fs_result_void_err(CYNA_FS_UNSUPPORTED);
    wchar_t *buffer = cyna_fs_utf16_path(path);
    if (buffer == NULL) return cyna_std_fs_result_void_err(CYNA_FS_INVALID_PATH);
    DWORD attributes = GetFileAttributesW(buffer);
    if (attributes == INVALID_FILE_ATTRIBUTES) {
        const CynaFsError err = cyna_map_fs_win_error(GetLastError());
        free(buffer);
        return cyna_std_fs_result_void_err(err);
    }
    if (windows_readonly) attributes |= FILE_ATTRIBUTE_READONLY;
    else attributes &= ~FILE_ATTRIBUTE_READONLY;
    const BOOL applied = SetFileAttributesW(buffer, attributes);
    const DWORD apply_error = applied ? ERROR_SUCCESS : GetLastError();
    free(buffer);
    if (!applied) return cyna_std_fs_result_void_err(cyna_map_fs_win_error(apply_error));
#else
    if (permissions_kind != 0) return cyna_std_fs_result_void_err(CYNA_FS_UNSUPPORTED);
    char *buffer = cyna_path_buf(path);
    if (buffer == NULL) return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
    const int applied = chmod(buffer, (mode_t)(unix_mode & 07777u));
    const int apply_errno = applied == 0 ? 0 : errno;
    cyna_runtime_tracked_free(buffer);
    if (applied != 0) return cyna_std_fs_result_void_err(cyna_map_fs_errno(apply_errno));
#endif
    return cyna_std_fs_result_void_ok();
}

#ifdef _WIN32
static CynaFsError cyna_std_fs_copy_win_source(
    const wchar_t *path,
    HANDLE *file_out,
    DWORD *attributes_out) {
    HANDLE file = CreateFileW(
        path,
        GENERIC_READ,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
        NULL,
        OPEN_EXISTING,
        FILE_FLAG_BACKUP_SEMANTICS,
        NULL);
    if (file == INVALID_HANDLE_VALUE) return cyna_map_fs_win_error(GetLastError());
    BY_HANDLE_FILE_INFORMATION info;
    if (!GetFileInformationByHandle(file, &info)) {
        const CynaFsError err = cyna_map_fs_win_error(GetLastError());
        CloseHandle(file);
        return err;
    }
    if (GetFileType(file) != FILE_TYPE_DISK) {
        CloseHandle(file);
        return CYNA_FS_NOT_REGULAR_FILE;
    }
    if ((info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
        CloseHandle(file);
        return CYNA_FS_IS_DIRECTORY;
    }
    *file_out = file;
    *attributes_out = info.dwFileAttributes;
    return CYNA_FS_NOT_FOUND;
}

static CynaFsError cyna_std_fs_copy_win_destination_state(const wchar_t *path) {
    const DWORD attributes = GetFileAttributesW(path);
    if (attributes == INVALID_FILE_ATTRIBUTES) {
        const DWORD err = GetLastError();
        return err == ERROR_FILE_NOT_FOUND || err == ERROR_PATH_NOT_FOUND
            ? CYNA_FS_NOT_FOUND : cyna_map_fs_win_error(err);
    }
    if ((attributes & FILE_ATTRIBUTE_DIRECTORY) != 0 &&
        (attributes & FILE_ATTRIBUTE_REPARSE_POINT) == 0) {
        return CYNA_FS_IS_DIRECTORY;
    }
    return CYNA_FS_ALREADY_EXISTS;
}

static CynaResultU64FsError cyna_std_fs_copy_windows(
    CynaString from,
    CynaString to,
    bool replace) {
    wchar_t *source_path = cyna_fs_utf16_path(from);
    wchar_t *destination_path = cyna_fs_utf16_path(to);
    if (source_path == NULL || destination_path == NULL) {
        free(source_path);
        free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_INVALID_PATH);
    }

    const CynaFsError destination_state = cyna_std_fs_copy_win_destination_state(destination_path);
    if (destination_state == CYNA_FS_IS_DIRECTORY) {
        free(source_path);
        free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_IS_DIRECTORY);
    }
    if (destination_state == CYNA_FS_ALREADY_EXISTS && !replace) {
        free(source_path);
        free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_ALREADY_EXISTS);
    }
    if (destination_state != CYNA_FS_NOT_FOUND && destination_state != CYNA_FS_ALREADY_EXISTS) {
        free(source_path);
        free(destination_path);
        return cyna_std_fs_result_u64_err(destination_state);
    }

    HANDLE source = INVALID_HANDLE_VALUE;
    DWORD source_attributes = 0;
    const CynaFsError source_error = cyna_std_fs_copy_win_source(source_path, &source, &source_attributes);
    if (source_error != CYNA_FS_NOT_FOUND) {
        free(source_path);
        free(destination_path);
        return cyna_std_fs_result_u64_err(source_error);
    }

    const size_t destination_len = wcslen(destination_path);
    wchar_t *output_path = destination_path;
    HANDLE output = INVALID_HANDLE_VALUE;
    bool owns_output_path = false;
    if (replace) {
        const size_t capacity = destination_len + 64u;
        output_path = (wchar_t *)malloc(capacity * sizeof(wchar_t));
        if (output_path != NULL) {
            const DWORD process_id = GetCurrentProcessId();
            for (unsigned attempt = 0; attempt < 1000u; ++attempt) {
                swprintf(
                    output_path,
                    capacity,
                    L"%ls.cyna-copy-%lu-%u",
                    destination_path,
                    (unsigned long)process_id,
                    attempt);
                output = CreateFileW(
                    output_path,
                    GENERIC_WRITE,
                    0,
                    NULL,
                    CREATE_NEW,
                    FILE_ATTRIBUTE_NORMAL,
                    NULL);
                if (output != INVALID_HANDLE_VALUE) break;
                if (GetLastError() != ERROR_FILE_EXISTS && GetLastError() != ERROR_ALREADY_EXISTS) break;
            }
        }
        owns_output_path = output_path != destination_path;
    } else {
        output = CreateFileW(
            destination_path,
            GENERIC_WRITE,
            0,
            NULL,
            CREATE_NEW,
            FILE_ATTRIBUTE_NORMAL,
            NULL);
    }

    if (output == INVALID_HANDLE_VALUE) {
        const CynaFsError err = cyna_map_fs_win_error(GetLastError());
        CloseHandle(source);
        if (owns_output_path && output_path != NULL) {
            DeleteFileW(output_path);
            free(output_path);
        }
        free(source_path);
        free(destination_path);
        return cyna_std_fs_result_u64_err(err);
    }

    unsigned char buffer[65536];
    uint64_t copied = 0;
    CynaFsError failure = CYNA_FS_NOT_FOUND;
    for (;;) {
        DWORD count = 0;
        if (!ReadFile(source, buffer, sizeof(buffer), &count, NULL)) {
            failure = cyna_map_fs_win_error(GetLastError());
            break;
        }
        if (count == 0) break;
        DWORD written = 0;
        while (written < count) {
            DWORD part = 0;
            if (!WriteFile(output, buffer + written, count - written, &part, NULL)) {
                failure = CYNA_FS_IO_ERROR;
                break;
            }
            written += part;
        }
        if (failure != CYNA_FS_NOT_FOUND) break;
        copied += count;
    }

    if (failure == CYNA_FS_NOT_FOUND) {
        DWORD final_attributes = source_attributes;
        final_attributes &= FILE_ATTRIBUTE_READONLY;
        final_attributes |= FILE_ATTRIBUTE_ARCHIVE;
        if (!SetFileAttributesW(output_path, final_attributes)) {
            failure = cyna_map_fs_win_error(GetLastError());
        }
    }
    if (!CloseHandle(output) && failure == CYNA_FS_NOT_FOUND) failure = CYNA_FS_IO_ERROR;
    CloseHandle(source);
    if (failure == CYNA_FS_NOT_FOUND && replace) {
        if (!MoveFileExW(
                output_path,
                destination_path,
                MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
            failure = cyna_map_fs_win_error(GetLastError());
        }
    }
    if (failure != CYNA_FS_NOT_FOUND) {
        DeleteFileW(output_path);
        if (replace) free(output_path);
        free(source_path);
        free(destination_path);
        return cyna_std_fs_result_u64_err(failure);
    }
    if (replace) free(output_path);
    free(source_path);
    free(destination_path);
    return cyna_std_fs_result_u64_ok(copied);
}
#else
static CynaFsError cyna_std_fs_copy_destination_state(const char *path) {
    struct stat status;
    if (lstat(path, &status) != 0) {
        return errno == ENOENT ? CYNA_FS_NOT_FOUND : cyna_map_fs_errno(errno);
    }
    return S_ISDIR(status.st_mode) ? CYNA_FS_IS_DIRECTORY : CYNA_FS_ALREADY_EXISTS;
}

static void cyna_std_fs_copy_cleanup(const char *path, const struct stat *owned, int descriptor) {
    struct stat current;
    if (lstat(path, &current) == 0 &&
        current.st_dev == owned->st_dev &&
        current.st_ino == owned->st_ino) {
        unlink(path);
    }
    if (descriptor >= 0) close(descriptor);
}

static CynaResultU64FsError cyna_std_fs_copy_posix(
    CynaString from,
    CynaString to,
    bool replace) {
    char *source_path = cyna_path_buf(from);
    char *destination_path = cyna_path_buf(to);
    if (source_path == NULL || destination_path == NULL) {
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_IO_ERROR);
    }

    const CynaFsError destination_state = cyna_std_fs_copy_destination_state(destination_path);
    if (destination_state == CYNA_FS_IS_DIRECTORY) {
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_IS_DIRECTORY);
    }
    if (destination_state == CYNA_FS_ALREADY_EXISTS && !replace) {
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_ALREADY_EXISTS);
    }
    if (destination_state != CYNA_FS_NOT_FOUND && destination_state != CYNA_FS_ALREADY_EXISTS) {
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(destination_state);
    }

    struct stat source_status;
    if (stat(source_path, &source_status) != 0) {
        const CynaFsError err = cyna_map_fs_errno(errno);
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(err);
    }
    if (S_ISDIR(source_status.st_mode)) {
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_IS_DIRECTORY);
    }
    if (!S_ISREG(source_status.st_mode)) {
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_NOT_REGULAR_FILE);
    }

    const int source_fd = open(source_path, O_RDONLY);
    if (source_fd < 0) {
        const CynaFsError err = cyna_map_fs_errno(errno);
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(err);
    }
    struct stat opened_source;
    if (fstat(source_fd, &opened_source) != 0) {
        const CynaFsError err = cyna_map_fs_errno(errno);
        close(source_fd);
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(err);
    }
    if (!S_ISREG(opened_source.st_mode)) {
        close(source_fd);
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_NOT_REGULAR_FILE);
    }

    char *output_path = destination_path;
    bool owns_output_path = false;
    int output_fd = -1;
    if (replace) {
        size_t capacity = strlen(destination_path) + 32u;
        output_path = (char *)cyna_runtime_tracked_alloc_site(capacity, __FILE__, __LINE__, "std.fs.copy.temp_path");
        if (output_path != NULL) {
            const int written = snprintf(output_path, capacity, "%s.cyna-copy-XXXXXX", destination_path);
            if (written < 0 || (size_t)written >= capacity) {
                cyna_runtime_tracked_free(output_path);
                output_path = NULL;
            } else {
                output_fd = mkstemp(output_path);
            }
        }
        owns_output_path = true;
    } else {
        output_fd = open(destination_path, O_WRONLY | O_CREAT | O_EXCL, 0600);
    }
    if (output_fd < 0) {
        const int output_errno = errno;
        CynaFsError err;
        if (output_path == NULL) {
            err = CYNA_FS_IO_ERROR;
        } else if (output_errno == EEXIST) {
            const CynaFsError state = cyna_std_fs_copy_destination_state(destination_path);
            err = state == CYNA_FS_IS_DIRECTORY ? state : CYNA_FS_ALREADY_EXISTS;
        } else {
            err = cyna_map_fs_errno(output_errno);
        }
        close(source_fd);
        if (owns_output_path) cyna_runtime_tracked_free(output_path);
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(err);
    }
    struct stat owned_output;
    if (fstat(output_fd, &owned_output) != 0) {
        close(output_fd);
        unlink(output_path);
        close(source_fd);
        if (owns_output_path) cyna_runtime_tracked_free(output_path);
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(CYNA_FS_IO_ERROR);
    }

    unsigned char buffer[65536];
    uint64_t copied = 0;
    CynaFsError failure = CYNA_FS_NOT_FOUND;
    for (;;) {
        ssize_t count = read(source_fd, buffer, sizeof(buffer));
        if (count < 0) {
            if (errno == EINTR) continue;
            failure = cyna_map_fs_errno(errno);
            break;
        }
        if (count == 0) break;
        ssize_t written = 0;
        while (written < count) {
            ssize_t part = write(output_fd, buffer + written, (size_t)(count - written));
            if (part < 0) {
                if (errno == EINTR) continue;
                failure = cyna_map_fs_errno(errno);
                break;
            }
            written += part;
        }
        if (failure != CYNA_FS_NOT_FOUND) break;
        copied += (uint64_t)count;
    }
    if (failure == CYNA_FS_NOT_FOUND && fchmod(output_fd, opened_source.st_mode & 07777) != 0) {
        failure = cyna_map_fs_errno(errno);
    }
    if (close(output_fd) != 0 && failure == CYNA_FS_NOT_FOUND) failure = CYNA_FS_IO_ERROR;
    close(source_fd);
    if (failure == CYNA_FS_NOT_FOUND && replace && rename(output_path, destination_path) != 0) {
        failure = cyna_map_fs_errno(errno);
        if (errno == EISDIR || errno == ENOTEMPTY) failure = CYNA_FS_IS_DIRECTORY;
    }
    if (failure != CYNA_FS_NOT_FOUND) {
        cyna_std_fs_copy_cleanup(output_path, &owned_output, -1);
        if (owns_output_path) cyna_runtime_tracked_free(output_path);
        cyna_runtime_tracked_free(source_path);
        cyna_runtime_tracked_free(destination_path);
        return cyna_std_fs_result_u64_err(failure);
    }
    if (owns_output_path) cyna_runtime_tracked_free(output_path);
    cyna_runtime_tracked_free(source_path);
    cyna_runtime_tracked_free(destination_path);
    return cyna_std_fs_result_u64_ok(copied);
}
#endif

CynaResultU64FsError cyna_std_fs_copy_file_raw(CynaString from, CynaString to, bool replace) {
    const int64_t from_len = cyna_string_logical_len(from);
    const int64_t to_len = cyna_string_logical_len(to);
    if (from_len <= 0 || to_len <= 0 ||
        memchr(from.ptr, 0, (size_t)from_len) != NULL ||
        memchr(to.ptr, 0, (size_t)to_len) != NULL) {
        return cyna_std_fs_result_u64_err(CYNA_FS_INVALID_PATH);
    }
#ifdef _WIN32
    return cyna_std_fs_copy_windows(from, to, replace);
#else
    return cyna_std_fs_copy_posix(from, to, replace);
#endif
}

static CynaResultListFsError cyna_std_fs_result_list_ok(void *value) {
    CynaResultListFsError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultListFsError cyna_std_fs_result_list_err(CynaFsError err) {
    CynaResultListFsError out;
    out.is_ok = 1;
    out.ok = NULL;
    out.err = (int32_t)err;
    return out;
}

static CynaResultBytesFsError cyna_std_fs_result_bytes_ok(void *value) {
    CynaResultBytesFsError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultBytesFsError cyna_std_fs_result_bytes_err(CynaFsError err) {
    CynaResultBytesFsError out;
    out.is_ok = 1;
    out.ok = NULL;
    out.err = (int32_t)err;
    return out;
}

static CynaResultHandleFsError cyna_std_fs_result_handle_ok(size_t value) {
    CynaResultHandleFsError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultHandleFsError cyna_std_fs_result_handle_err(CynaFsError err) {
    CynaResultHandleFsError out;
    out.is_ok = 1;
    out.ok = 0;
    out.err = (int32_t)err;
    return out;
}

static CynaResultSizeIoError cyna_std_fs_result_size_io_ok(size_t value) {
    CynaResultSizeIoError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = 0;
    return out;
}

static CynaResultSizeIoError cyna_std_fs_result_size_io_err(int32_t error) {
    CynaResultSizeIoError out;
    out.is_ok = 1;
    out.ok = 0;
    out.err = error;
    return out;
}

static CynaResultVoidIoError cyna_std_fs_result_void_io(int failed) {
    CynaResultVoidIoError out;
    out.is_ok = (uint8_t)(failed != 0);
    out.ok = 0;
    out.err = failed != 0 ? 1 : 0; // IoError.write_failed
    return out;
}

static int cyna_std_fs_prepare_binary_stream(FILE *file) {
#ifdef _WIN32
    if (file == stdin || file == stdout || file == stderr) {
        return _setmode(_fileno(file), _O_BINARY) != -1;
    }
#else
    (void)file;
#endif
    return 1;
}

static int cyna_std_fs_open_mode_valid(uint8_t mode) {
    if ((mode & (uint8_t)~0x3Fu) != 0) return 0;
    if ((mode & (1u | 2u)) == 0) return 0;
    if ((mode & 2u) == 0 && (mode & (4u | 8u | 16u | 32u)) != 0) return 0;
    if ((mode & 32u) != 0 && (mode & (4u | 8u)) != 0) return 0;
    return 1;
}

CynaResultHandleFsError cyna_std_fs_file_open_raw(CynaString path, uint8_t mode) {
    if (!cyna_std_fs_open_mode_valid(mode)) {
        cyna_string_release(path);
        return cyna_std_fs_result_handle_err(CYNA_FS_INVALID_MODE);
    }

    const int64_t length = cyna_string_logical_len(path);
    if (length != 0 && memchr(path.ptr, 0, (size_t)length) != NULL) {
        cyna_string_release(path);
        return cyna_std_fs_result_handle_err(CYNA_FS_INVALID_PATH);
    }
    char *path_buf = cyna_path_buf(path);
    cyna_string_release(path);
    if (path_buf == NULL) return cyna_std_fs_result_handle_err(CYNA_FS_IO_ERROR);

    const int readable = (mode & 1u) != 0;
    const int writable = (mode & 2u) != 0;
    const int append = (mode & 16u) != 0;
    int flags;
    const char *file_mode;
    if (readable && writable) {
        flags = O_RDWR;
        file_mode = append ? "a+b" : "r+b";
    } else if (writable) {
        flags = O_WRONLY;
        file_mode = append ? "ab" : "wb";
    } else {
        flags = O_RDONLY;
        file_mode = "rb";
    }
    if ((mode & 32u) != 0) flags |= O_CREAT | O_EXCL;
    else if ((mode & 4u) != 0) flags |= O_CREAT;
    if ((mode & 8u) != 0) flags |= O_TRUNC;
    if (append) flags |= O_APPEND;

#ifdef _WIN32
    flags |= _O_BINARY;
    const int fd = _open(path_buf, flags, _S_IREAD | _S_IWRITE);
    const int saved_errno = errno;
    cyna_runtime_tracked_free(path_buf);
    if (fd < 0) return cyna_std_fs_result_handle_err(cyna_map_fs_errno(saved_errno));
    FILE *file = _fdopen(fd, file_mode);
    const int fdopen_errno = errno;
    if (file == NULL) {
        _close(fd);
        return cyna_std_fs_result_handle_err(cyna_map_fs_errno(fdopen_errno));
    }
#else
    const int fd = open(path_buf, flags, 0666);
    const int saved_errno = errno;
    cyna_runtime_tracked_free(path_buf);
    if (fd < 0) return cyna_std_fs_result_handle_err(cyna_map_fs_errno(saved_errno));
    FILE *file = fdopen(fd, file_mode);
    const int fdopen_errno = errno;
    if (file == NULL) {
        close(fd);
        return cyna_std_fs_result_handle_err(cyna_map_fs_errno(fdopen_errno));
    }
#endif
    return cyna_std_fs_result_handle_ok((size_t)(uintptr_t)file);
}

CynaResultSizeIoError cyna_std_fs_file_read_raw(size_t handle, CynaBytes dest) {
    FILE *file = (FILE *)(uintptr_t)handle;
    if (file == NULL || dest.len < 0 || (dest.len != 0 && dest.ptr == NULL)) {
        return cyna_std_fs_result_size_io_err(3); // IoError.invalid_count
    }
    if (!cyna_std_fs_prepare_binary_stream(file)) return cyna_std_fs_result_size_io_err(0);
    if (dest.len == 0) return cyna_std_fs_result_size_io_ok(0);
    const size_t count = fread(dest.ptr, 1, (size_t)dest.len, file);
    if (count == 0 && ferror(file)) return cyna_std_fs_result_size_io_err(0); // IoError.read_failed
    return cyna_std_fs_result_size_io_ok(count);
}

CynaResultSizeIoError cyna_std_fs_file_write_raw(size_t handle, CynaBytes data) {
    FILE *file = (FILE *)(uintptr_t)handle;
    if (file == NULL || data.len < 0 || (data.len != 0 && data.ptr == NULL)) {
        return cyna_std_fs_result_size_io_err(3); // IoError.invalid_count
    }
    if (!cyna_std_fs_prepare_binary_stream(file)) return cyna_std_fs_result_size_io_err(1);
    if (data.len == 0) return cyna_std_fs_result_size_io_ok(0);
    const size_t count = fwrite(data.ptr, 1, (size_t)data.len, file);
    if (count == 0 && ferror(file)) return cyna_std_fs_result_size_io_err(1); // IoError.write_failed
    return cyna_std_fs_result_size_io_ok(count);
}

CynaResultVoidIoError cyna_std_fs_file_flush_raw(size_t handle) {
    FILE *file = (FILE *)(uintptr_t)handle;
    if (file == NULL) return cyna_std_fs_result_void_io(1);
    return cyna_std_fs_result_void_io(fflush(file));
}

CynaResultVoidFsError cyna_std_fs_file_close_raw(size_t handle) {
    FILE *file = (FILE *)(uintptr_t)handle;
    if (file == NULL) return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
    if (fclose(file) != 0) return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
    return cyna_std_fs_result_void_ok();
}

static CynaResultOptionalRawDirEntryFsError cyna_std_fs_result_optional_raw_dir_entry_ok(CynaOptionalRawDirEntry value) {
    CynaResultOptionalRawDirEntryFsError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultOptionalRawDirEntryFsError cyna_std_fs_result_optional_raw_dir_entry_err(CynaFsError err) {
    CynaResultOptionalRawDirEntryFsError out;
    out.is_ok = 1;
    out.ok.is_some = 0;
    out.ok.value.name.ptr = NULL;
    out.ok.value.name.len = 0;
    out.ok.value.kind = 0;
    out.err = (int32_t)err;
    return out;
}

static CynaResultOptionalRawWalkEntryFsError cyna_std_fs_result_optional_raw_walk_entry_ok(CynaOptionalRawWalkEntry value) {
    CynaResultOptionalRawWalkEntryFsError out;
    out.is_ok = 0;
    out.ok = value;
    out.err = CYNA_FS_NOT_FOUND;
    return out;
}

static CynaResultOptionalRawWalkEntryFsError cyna_std_fs_result_optional_raw_walk_entry_err(CynaFsError err) {
    CynaResultOptionalRawWalkEntryFsError out;
    out.is_ok = 1;
    out.ok.is_some = 0;
    out.ok.value.path.ptr = NULL;
    out.ok.value.path.len = 0;
    out.ok.value.kind = 0;
    out.ok.value.depth = 0;
    out.err = (int32_t)err;
    return out;
}

CynaResultStringFsError cyna_std_fs_read_file(CynaString path) {
    char *path_buf = cyna_path_buf(path);
    cyna_string_release(path);
    if (path_buf == NULL) return cyna_std_fs_result_string_err(CYNA_FS_IO_ERROR);

    FILE *file = fopen(path_buf, "rb");
    cyna_runtime_tracked_free(path_buf);
    if (file == NULL) return cyna_std_fs_result_string_err(cyna_map_fs_errno(errno));

    if (fseek(file, 0, SEEK_END) != 0) {
        fclose(file);
        return cyna_std_fs_result_string_err(CYNA_FS_IO_ERROR);
    }
    long size_long = ftell(file);
    if (size_long < 0) {
        fclose(file);
        return cyna_std_fs_result_string_err(CYNA_FS_IO_ERROR);
    }
    if (fseek(file, 0, SEEK_SET) != 0) {
        fclose(file);
        return cyna_std_fs_result_string_err(CYNA_FS_IO_ERROR);
    }

    int64_t size = (int64_t)size_long;
    CynaString value = cyna_runtime_string_new_uninit(size);
    if (size != 0) {
        size_t read = fread((char *)value.ptr, 1, (size_t)size, file);
        if (read != (size_t)size) {
            cyna_string_release(value);
            fclose(file);
            return cyna_std_fs_result_string_err(CYNA_FS_IO_ERROR);
        }
    }
    fclose(file);
    if (!cyna_runtime_utf8_valid((const unsigned char *)value.ptr, (size_t)size)) {
        cyna_string_release(value);
        return cyna_std_fs_result_string_err(CYNA_FS_INVALID_UTF8);
    }
    return cyna_std_fs_result_string_ok(value);
}

CynaResultBytesFsError cyna_std_fs_read_bytes(CynaString path) {
    char *path_buf = cyna_path_buf(path);
    cyna_string_release(path);
    if (path_buf == NULL) return cyna_std_fs_result_bytes_err(CYNA_FS_IO_ERROR);

    FILE *file = fopen(path_buf, "rb");
    cyna_runtime_tracked_free(path_buf);
    if (file == NULL) return cyna_std_fs_result_bytes_err(cyna_map_fs_errno(errno));

    if (fseek(file, 0, SEEK_END) != 0) {
        fclose(file);
        return cyna_std_fs_result_bytes_err(CYNA_FS_IO_ERROR);
    }
    long size_long = ftell(file);
    if (size_long < 0) {
        fclose(file);
        return cyna_std_fs_result_bytes_err(CYNA_FS_IO_ERROR);
    }
    if (fseek(file, 0, SEEK_SET) != 0) {
        fclose(file);
        return cyna_std_fs_result_bytes_err(CYNA_FS_IO_ERROR);
    }

    int64_t size = (int64_t)size_long;
    CynaDense *dense = cyna_new_bytes_dense(size);
    if (dense == NULL) {
        fclose(file);
        return cyna_std_fs_result_bytes_err(CYNA_FS_IO_ERROR);
    }
    if (size != 0) {
        if (fread(dense->data, 1, (size_t)size, file) != (size_t)size) {
            cyna_runtime_tracked_free(dense->data);
            cyna_runtime_tracked_free(dense);
            fclose(file);
            return cyna_std_fs_result_bytes_err(CYNA_FS_IO_ERROR);
        }
    }
    fclose(file);
    return cyna_std_fs_result_bytes_ok(dense);
}

CynaResultVoidFsError cyna_std_fs_write_bytes_raw(CynaString path, CynaBytes data) {
    char *path_buf = cyna_path_buf(path);
    cyna_string_release(path);
    if (path_buf == NULL) return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);

    FILE *file = fopen(path_buf, "wb");
    cyna_runtime_tracked_free(path_buf);
    if (file == NULL) return cyna_std_fs_result_void_err(cyna_map_fs_errno(errno));
    if (data.len != 0) {
        if (fwrite(data.ptr, 1, (size_t)data.len, file) != (size_t)data.len) {
            fclose(file);
            return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
        }
    }
    if (fclose(file) != 0) return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
    return cyna_std_fs_result_void_ok();
}

int32_t cyna_std_fs_exists_status(CynaString path) {
    char *path_buf = cyna_path_buf(path);
    cyna_string_release(path);
    if (path_buf == NULL) return 5;
#ifdef _WIN32
    int rc = _access(path_buf, 0);
#else
    int rc = access(path_buf, F_OK);
#endif
    int err = errno;
    cyna_runtime_tracked_free(path_buf);
    if (rc == 0) return 1;
    if (err == ENOENT) return 0;
    switch (cyna_map_fs_errno(err)) {
        case CYNA_FS_NOT_FOUND: return 0;
        case CYNA_FS_PERMISSION_DENIED: return 2;
        case CYNA_FS_ALREADY_EXISTS: return 3;
        case CYNA_FS_INVALID_PATH: return 4;
        default: return 5;
    }
}

static int cyna_std_fs_path_separator(char byte) {
#ifdef _WIN32
    return byte == '/' || byte == '\\';
#else
    return byte == '/';
#endif
}

static int cyna_std_fs_make_dir_one(const char *path) {
#ifdef _WIN32
    if (_mkdir(path) == 0) return 0;
#else
    if (mkdir(path, 0777) == 0) return 0;
#endif
    return errno;
}

static int cyna_std_fs_is_directory(const char *path) {
#ifdef _WIN32
    struct _stat status;
    if (_stat(path, &status) != 0) return 0;
    return (status.st_mode & _S_IFDIR) != 0;
#else
    struct stat status;
    if (stat(path, &status) != 0) return 0;
    return S_ISDIR(status.st_mode);
#endif
}

static int cyna_std_fs_make_dir_recursive(const char *path) {
    if (cyna_std_fs_is_directory(path)) return 0;

    size_t len = strlen(path);
    char *buffer = (char *)malloc(len + 1u);
    if (buffer == NULL) return ENOMEM;
    memcpy(buffer, path, len + 1u);

    while (len > 1u && cyna_std_fs_path_separator(buffer[len - 1u])) {
        buffer[--len] = '\0';
    }

    size_t start = 0;
#ifdef _WIN32
    if (len >= 2u && buffer[1] == ':') {
        start = 2u;
        if (start < len && cyna_std_fs_path_separator(buffer[start])) start += 1u;
    }
#else
    if (len > 0u && cyna_std_fs_path_separator(buffer[0])) start = 1u;
#endif

    for (size_t index = start; index < len; index += 1u) {
        if (!cyna_std_fs_path_separator(buffer[index])) continue;
        const char saved = buffer[index];
        buffer[index] = '\0';
        if (index > start) {
            const int err = cyna_std_fs_make_dir_one(buffer);
            if (err != 0 && err != EEXIST) {
                free(buffer);
                return err;
            }
        }
        buffer[index] = saved;
    }

    int err = cyna_std_fs_make_dir_one(buffer);
    if (err == EEXIST && cyna_std_fs_is_directory(buffer)) err = 0;
    free(buffer);
    return err;
}

CynaResultVoidFsError cyna_std_fs_make_dir_raw(CynaString path, bool recursive) {
    char *path_buf = cyna_path_buf(path);
    cyna_string_release(path);
    if (path_buf == NULL) return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
    const int err = recursive
        ? cyna_std_fs_make_dir_recursive(path_buf)
        : cyna_std_fs_make_dir_one(path_buf);
    cyna_runtime_tracked_free(path_buf);
    if (err == 0) return cyna_std_fs_result_void_ok();
    return cyna_std_fs_result_void_err(cyna_map_fs_errno(err));
}

static int cyna_std_fs_join_path(char *out, size_t out_len, const char *parent, const char *name) {
    const size_t parent_len = strlen(parent);
    const size_t name_len = strlen(name);
    const int needs_separator = parent_len != 0 && !cyna_std_fs_path_separator(parent[parent_len - 1u]);
    if (parent_len + (size_t)needs_separator + name_len + 1u > out_len) return ENAMETOOLONG;
    memcpy(out, parent, parent_len);
    size_t offset = parent_len;
#ifdef _WIN32
    if (needs_separator) out[offset++] = '\\';
#else
    if (needs_separator) out[offset++] = '/';
#endif
    memcpy(out + offset, name, name_len + 1u);
    return 0;
}

#ifdef _WIN32
static int cyna_std_fs_remove_tree(const char *path) {
    size_t len = strlen(path);
    char *pattern = (char *)malloc(len + 3u);
    if (pattern == NULL) return ENOMEM;
    memcpy(pattern, path, len);
    if (len != 0u && !cyna_std_fs_path_separator(pattern[len - 1u])) pattern[len++] = '\\';
    pattern[len++] = '*';
    pattern[len] = '\0';

    struct _finddata_t entry;
    intptr_t search = _findfirst(pattern, &entry);
    int err = errno;
    free(pattern);
    if (search == -1) {
        if (err == ENOENT) return 0;
        return err;
    }

    for (;;) {
        if (strcmp(entry.name, ".") != 0 && strcmp(entry.name, "..") != 0) {
            const size_t child_len = strlen(path) + strlen(entry.name) + 2u;
            char *child = (char *)malloc(child_len);
            if (child == NULL) {
                err = ENOMEM;
                break;
            }
            const int join_err = cyna_std_fs_join_path(child, child_len, path, entry.name);
            if (join_err != 0) {
                free(child);
                err = join_err;
                break;
            }
            if ((entry.attrib & _A_SUBDIR) != 0) err = cyna_std_fs_remove_tree(child);
            else err = _unlink(child) == 0 ? 0 : errno;
            free(child);
            if (err != 0) break;
        }
        if (_findnext(search, &entry) != 0) {
            err = errno == ENOENT ? 0 : errno;
            break;
        }
    }
    _findclose(search);
    if (err != 0) return err;
    return _rmdir(path) == 0 ? 0 : errno;
}
#else
static int cyna_std_fs_remove_tree(const char *path) {
    struct stat status;
    if (lstat(path, &status) != 0) return errno;
    if (!S_ISDIR(status.st_mode)) return ENOTDIR;

    DIR *dir = opendir(path);
    if (dir == NULL) return errno;
    int err = 0;
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        const size_t child_len = strlen(path) + strlen(entry->d_name) + 2u;
        char *child = (char *)malloc(child_len);
        if (child == NULL) {
            err = ENOMEM;
            break;
        }
        const int join_err = cyna_std_fs_join_path(child, child_len, path, entry->d_name);
        if (join_err != 0) {
            free(child);
            err = join_err;
            break;
        }
        err = cyna_std_fs_remove_tree(child);
        free(child);
        if (err != 0) break;
    }
    if (closedir(dir) != 0 && err == 0) err = errno;
    if (err == 0 && rmdir(path) != 0) err = errno;
    return err;
}
#endif

CynaResultVoidFsError cyna_std_fs_remove_dir_raw(CynaString path, bool recursive) {
    char *path_buf = cyna_path_buf(path);
    cyna_string_release(path);
    if (path_buf == NULL) return cyna_std_fs_result_void_err(CYNA_FS_IO_ERROR);
    int err;
    if (recursive) {
        err = cyna_std_fs_remove_tree(path_buf);
    } else {
#ifdef _WIN32
        err = _rmdir(path_buf) == 0 ? 0 : errno;
#else
        err = rmdir(path_buf) == 0 ? 0 : errno;
#endif
    }
    cyna_runtime_tracked_free(path_buf);
    if (err == 0) return cyna_std_fs_result_void_ok();
    return cyna_std_fs_result_void_err(cyna_map_fs_errno(err));
}

#ifdef _WIN32
typedef struct {
    intptr_t search;
    struct _finddata_t entry;
    uint8_t pending;
} CynaWindowsDir;
#endif

static CynaResultHandleFsError cyna_std_fs_open_dir_buf(const char *path_buf) {
#ifdef _WIN32
    struct _stat directory_info;
    if (_stat(path_buf, &directory_info) != 0) {
        int err = errno;
        return cyna_std_fs_result_handle_err(cyna_map_fs_errno(err));
    }
    if (!(directory_info.st_mode & _S_IFDIR)) {
        return cyna_std_fs_result_handle_err(CYNA_FS_INVALID_PATH);
    }
    size_t len = strlen(path_buf);
    char *pattern = (char *)malloc(len + 3);
    if (pattern == NULL) {
        return cyna_std_fs_result_handle_err(CYNA_FS_IO_ERROR);
    }
    memcpy(pattern, path_buf, len);
    if (len && path_buf[len - 1] != '/' && path_buf[len - 1] != '\\') pattern[len++] = '\\';
    pattern[len++] = '*';
    pattern[len] = '\0';
    CynaWindowsDir *handle = (CynaWindowsDir *)malloc(sizeof(CynaWindowsDir));
    if (handle == NULL) {
        free(pattern);
        return cyna_std_fs_result_handle_err(CYNA_FS_IO_ERROR);
    }
    handle->search = _findfirst(pattern, &handle->entry);
    int err = errno;
    free(pattern);
    if (handle->search == -1 && err != ENOENT) {
        free(handle);
        return cyna_std_fs_result_handle_err(cyna_map_fs_errno(err));
    }
    handle->pending = handle->search != -1;
    return cyna_std_fs_result_handle_ok((size_t)handle);
#else
    DIR *dir = opendir(path_buf);
    if (dir == NULL) {
        return cyna_std_fs_result_handle_err(cyna_map_fs_errno(errno));
    }
    return cyna_std_fs_result_handle_ok((size_t)dir);
#endif
}

CynaResultHandleFsError cyna_std_fs_open_dir(CynaString path) {
    char *path_buf = cyna_path_buf(path);
    cyna_string_release(path);
    if (path_buf == NULL) return cyna_std_fs_result_handle_err(CYNA_FS_IO_ERROR);
    const CynaResultHandleFsError result = cyna_std_fs_open_dir_buf(path_buf);
    cyna_runtime_tracked_free(path_buf);
    return result;
}

CynaResultOptionalRawDirEntryFsError cyna_std_fs_read_dir_next(size_t handle) {
#ifdef _WIN32
    CynaWindowsDir *win_dir = (CynaWindowsDir *)handle;
    if (win_dir == NULL) return cyna_std_fs_result_optional_raw_dir_entry_err(CYNA_FS_IO_ERROR);
    if (win_dir->search == -1) {
        return cyna_std_fs_result_optional_raw_dir_entry_ok((CynaOptionalRawDirEntry){
            .is_some = 0,
            .value = { .name = { .ptr = NULL, .len = 0 }, .kind = 0 },
        });
    }
    if (win_dir->pending) {
        win_dir->pending = 0;
    } else if (_findnext(win_dir->search, &win_dir->entry) != 0) {
        if (errno != ENOENT) return cyna_std_fs_result_optional_raw_dir_entry_err(cyna_map_fs_errno(errno));
        return cyna_std_fs_result_optional_raw_dir_entry_ok((CynaOptionalRawDirEntry){
            .is_some = 0,
            .value = { .name = { .ptr = NULL, .len = 0 }, .kind = 0 },
        });
    }
    return cyna_std_fs_result_optional_raw_dir_entry_ok((CynaOptionalRawDirEntry){
        .is_some = 1,
        .value = {
            .name = cyna_copy_bytes_as_string(win_dir->entry.name, (int64_t)strlen(win_dir->entry.name)),
            .kind = (win_dir->entry.attrib & FILE_ATTRIBUTE_REPARSE_POINT) ? 2
                : (win_dir->entry.attrib & _A_SUBDIR) ? 1 : 0,
        },
    });
#else
    DIR *dir = (DIR *)handle;
    errno = 0;
    struct dirent *entry = readdir(dir);
    if (entry == NULL) {
        if (errno != 0) return cyna_std_fs_result_optional_raw_dir_entry_err(cyna_map_fs_errno(errno));
        return cyna_std_fs_result_optional_raw_dir_entry_ok((CynaOptionalRawDirEntry){
            .is_some = 0,
            .value = { .name = { .ptr = NULL, .len = 0 }, .kind = 0 },
        });
    }
    return cyna_std_fs_result_optional_raw_dir_entry_ok((CynaOptionalRawDirEntry){
        .is_some = 1,
        .value = {
            .name = cyna_copy_bytes_as_string(entry->d_name, (int64_t)strlen(entry->d_name)),
            .kind = entry->d_type == DT_DIR ? 1
                : entry->d_type == DT_REG ? 0
                : entry->d_type == DT_LNK ? 2 : 3,
        },
    });
#endif
}

void cyna_std_fs_close_dir(size_t handle) {
#ifdef _WIN32
    CynaWindowsDir *win_dir = (CynaWindowsDir *)handle;
    if (win_dir == NULL) return;
    if (win_dir->search != -1) _findclose(win_dir->search);
    free(win_dir);
#else
    DIR *dir = (DIR *)handle;
    if (dir == NULL) return;
    closedir(dir);
#endif
}

typedef struct {
    size_t handle;
    char *path;
} CynaWalkFrame;

typedef struct {
    char *root_path;
    int32_t root_kind;
    uint8_t root_pending;
    uint8_t terminal;
    int32_t pending_error;
    CynaWalkFrame *frames;
    size_t frames_len;
    size_t frames_cap;
} CynaWalker;

static char *cyna_std_fs_walk_dup(const char *path) {
    const size_t len = strlen(path);
    if (len == SIZE_MAX) return NULL;
    char *copy = (char *)malloc(len + 1u);
    if (copy == NULL) return NULL;
    memcpy(copy, path, len + 1u);
    return copy;
}

static void cyna_std_fs_walk_close_frames(CynaWalker *walker) {
    for (size_t i = 0; i < walker->frames_len; i++) {
        cyna_std_fs_close_dir(walker->frames[i].handle);
        free(walker->frames[i].path);
    }
    free(walker->frames);
    walker->frames = NULL;
    walker->frames_len = 0;
    walker->frames_cap = 0;
}

static void cyna_std_fs_walk_finish(CynaWalker *walker) {
    cyna_std_fs_walk_close_frames(walker);
    free(walker->root_path);
    walker->root_path = NULL;
    walker->terminal = 1;
}

static CynaFsError cyna_std_fs_walk_push_frame(CynaWalker *walker, char *path) {
    const CynaResultHandleFsError opened = cyna_std_fs_open_dir_buf(path);
    if (opened.is_ok != 0) return (CynaFsError)opened.err;

    if (walker->frames_len == walker->frames_cap) {
        const size_t next_cap = walker->frames_cap == 0 ? 8u : walker->frames_cap * 2u;
        if (next_cap < walker->frames_cap || next_cap > SIZE_MAX / sizeof(CynaWalkFrame)) {
            cyna_std_fs_close_dir(opened.ok);
            return CYNA_FS_IO_ERROR;
        }
        CynaWalkFrame *grown = (CynaWalkFrame *)realloc(walker->frames, next_cap * sizeof(CynaWalkFrame));
        if (grown == NULL) {
            cyna_std_fs_close_dir(opened.ok);
            return CYNA_FS_IO_ERROR;
        }
        walker->frames = grown;
        walker->frames_cap = next_cap;
    }

    walker->frames[walker->frames_len++] = (CynaWalkFrame){
        .handle = opened.ok,
        .path = path,
    };
    return CYNA_FS_NOT_FOUND;
}

static void cyna_std_fs_walk_pop_frame(CynaWalker *walker) {
    if (walker->frames_len == 0) return;
    CynaWalkFrame *frame = &walker->frames[--walker->frames_len];
    cyna_std_fs_close_dir(frame->handle);
    free(frame->path);
    frame->handle = 0;
    frame->path = NULL;
}

static CynaFsError cyna_std_fs_walk_join_path(char **out, const char *parent, const char *name) {
    const size_t parent_len = strlen(parent);
    const size_t name_len = strlen(name);
    const uint8_t needs_separator = parent_len != 0 && !cyna_std_fs_path_separator(parent[parent_len - 1u]);
    if (parent_len > SIZE_MAX - needs_separator ||
        parent_len + needs_separator > SIZE_MAX - name_len ||
        parent_len + needs_separator + name_len == SIZE_MAX) {
        return CYNA_FS_INVALID_PATH;
    }
    const size_t len = parent_len + needs_separator + name_len;
    char *path = (char *)malloc(len + 1u);
    if (path == NULL) return CYNA_FS_IO_ERROR;
    memcpy(path, parent, parent_len);
    size_t offset = parent_len;
#ifdef _WIN32
    if (needs_separator) path[offset++] = '\\';
#else
    if (needs_separator) path[offset++] = '/';
#endif
    memcpy(path + offset, name, name_len + 1u);
    *out = path;
    return CYNA_FS_NOT_FOUND;
}

CynaResultHandleFsError cyna_std_fs_walk_open_raw(CynaString path) {
    const CynaResultRawMetadataFsError metadata = cyna_std_fs_metadata_raw(path, false);
    char *root_path = metadata.is_ok == 0 ? cyna_path_buf(path) : NULL;
    cyna_string_release(path);
    if (metadata.is_ok != 0) return cyna_std_fs_result_handle_err((CynaFsError)metadata.err);
    if (root_path == NULL) return cyna_std_fs_result_handle_err(CYNA_FS_IO_ERROR);

    CynaWalker *walker = (CynaWalker *)calloc(1u, sizeof(CynaWalker));
    if (walker == NULL) {
        cyna_runtime_tracked_free(root_path);
        return cyna_std_fs_result_handle_err(CYNA_FS_IO_ERROR);
    }
    walker->root_path = cyna_std_fs_walk_dup(root_path);
    walker->root_kind = metadata.ok.kind;
    walker->root_pending = 1;
    if (walker->root_path == NULL) {
        cyna_runtime_tracked_free(root_path);
        free(walker);
        return cyna_std_fs_result_handle_err(CYNA_FS_IO_ERROR);
    }

    if (metadata.ok.kind == 1) {
        char *frame_path = cyna_std_fs_walk_dup(root_path);
        if (frame_path == NULL) {
            cyna_runtime_tracked_free(root_path);
            free(walker->root_path);
            free(walker);
            return cyna_std_fs_result_handle_err(CYNA_FS_IO_ERROR);
        }
        const CynaFsError pushed = cyna_std_fs_walk_push_frame(walker, frame_path);
        if (pushed != CYNA_FS_NOT_FOUND) {
            free(frame_path);
            cyna_runtime_tracked_free(root_path);
            free(walker->root_path);
            free(walker);
            return cyna_std_fs_result_handle_err(pushed);
        }
    }

    cyna_runtime_tracked_free(root_path);
    return cyna_std_fs_result_handle_ok((size_t)(uintptr_t)walker);
}

CynaResultOptionalRawWalkEntryFsError cyna_std_fs_walk_next_raw(size_t handle) {
    CynaWalker *walker = (CynaWalker *)(uintptr_t)handle;
    if (walker == NULL) {
        return cyna_std_fs_result_optional_raw_walk_entry_err(CYNA_FS_IO_ERROR);
    }
    if (walker->terminal) {
        return cyna_std_fs_result_optional_raw_walk_entry_ok((CynaOptionalRawWalkEntry){
            .is_some = 0,
            .value = { .path = { .ptr = NULL, .len = 0 }, .kind = 0, .depth = 0 },
        });
    }
    if (walker->root_pending) {
        const size_t len = strlen(walker->root_path);
        if (len > INT64_MAX) return cyna_std_fs_result_optional_raw_walk_entry_err(CYNA_FS_IO_ERROR);
        const CynaOptionalRawWalkEntry entry = {
            .is_some = 1,
            .value = {
                .path = cyna_copy_bytes_as_string(walker->root_path, (int64_t)len),
                .kind = walker->root_kind,
                .depth = 0,
            },
        };
        walker->root_pending = 0;
        if (walker->root_kind != 1) cyna_std_fs_walk_finish(walker);
        return cyna_std_fs_result_optional_raw_walk_entry_ok(entry);
    }
    if (walker->pending_error != CYNA_FS_NOT_FOUND) {
        const CynaFsError err = (CynaFsError)walker->pending_error;
        walker->pending_error = CYNA_FS_NOT_FOUND;
        cyna_std_fs_walk_finish(walker);
        return cyna_std_fs_result_optional_raw_walk_entry_err(err);
    }

    for (;;) {
        if (walker->frames_len == 0) {
            cyna_std_fs_walk_finish(walker);
            return cyna_std_fs_result_optional_raw_walk_entry_ok((CynaOptionalRawWalkEntry){
                .is_some = 0,
                .value = { .path = { .ptr = NULL, .len = 0 }, .kind = 0, .depth = 0 },
            });
        }

        CynaWalkFrame *frame = &walker->frames[walker->frames_len - 1u];
        const CynaResultOptionalRawDirEntryFsError next = cyna_std_fs_read_dir_next(frame->handle);
        if (next.is_ok != 0) {
            const CynaFsError err = (CynaFsError)next.err;
            cyna_std_fs_walk_finish(walker);
            return cyna_std_fs_result_optional_raw_walk_entry_err(err);
        }
        if (next.ok.is_some == 0) {
            cyna_std_fs_walk_pop_frame(walker);
            continue;
        }

        const CynaString name = next.ok.value.name;
        const size_t name_logical_len = (size_t)cyna_string_logical_len(name);
        if ((name_logical_len == 1 && name.ptr[0] == '.') ||
            (name_logical_len == 2 && name.ptr[0] == '.' && name.ptr[1] == '.')) {
            cyna_string_release(name);
            continue;
        }

        char *child_path = NULL;
        CynaFsError step = cyna_std_fs_walk_join_path(&child_path, frame->path, name.ptr);
        cyna_string_release(name);
        if (step != CYNA_FS_NOT_FOUND) {
            cyna_std_fs_walk_finish(walker);
            return cyna_std_fs_result_optional_raw_walk_entry_err(step);
        }

        const size_t depth = walker->frames_len;
        const int32_t kind = next.ok.value.kind;
        uint8_t frame_owns_path = 0;
        if (kind == 1) {
            step = cyna_std_fs_walk_push_frame(walker, child_path);
            if (step == CYNA_FS_NOT_FOUND) {
                frame_owns_path = 1;
            } else {
                walker->pending_error = step;
            }
        }

        const size_t child_len = strlen(child_path);
        if (child_len > INT64_MAX) {
            free(child_path);
            cyna_std_fs_walk_finish(walker);
            return cyna_std_fs_result_optional_raw_walk_entry_err(CYNA_FS_IO_ERROR);
        }
        const CynaOptionalRawWalkEntry entry = {
            .is_some = 1,
            .value = {
                .path = cyna_copy_bytes_as_string(child_path, (int64_t)child_len),
                .kind = kind,
                .depth = depth,
            },
        };
        if (frame_owns_path == 0) free(child_path);
        return cyna_std_fs_result_optional_raw_walk_entry_ok(entry);
    }
}

void cyna_std_fs_walk_close_raw(size_t handle) {
    CynaWalker *walker = (CynaWalker *)(uintptr_t)handle;
    if (walker == NULL) return;
    cyna_std_fs_walk_finish(walker);
    free(walker);
}
