#if defined(__linux__) && !defined(CYNA_FREESTANDING) && !defined(_GNU_SOURCE)
#define _GNU_SOURCE 1
#endif

#include "cyna.h"
#include "failure_trace.h"

#ifdef CYNA_FREESTANDING
static void *cyna_memcpy(void *dst, const void *src, size_t len) {
    unsigned char *out = (unsigned char *)dst;
    const unsigned char *in = (const unsigned char *)src;
    size_t i;
    for (i = 0; i < len; i += 1) out[i] = in[i];
    return dst;
}

static int cyna_memcmp(const void *lhs, const void *rhs, size_t len) {
    const unsigned char *a = (const unsigned char *)lhs;
    const unsigned char *b = (const unsigned char *)rhs;
    size_t i;
    for (i = 0; i < len; i += 1) {
        if (a[i] != b[i]) return (int)a[i] - (int)b[i];
    }
    return 0;
}

static void *cyna_memset(void *dst, int value, size_t len) {
    unsigned char *out = (unsigned char *)dst;
    unsigned char byte = (unsigned char)value;
    size_t i;
    for (i = 0; i < len; i += 1) out[i] = byte;
    return dst;
}

#define memcpy cyna_memcpy
#define memcmp cyna_memcmp
#define memset cyna_memset
#else
#if !defined(_WIN32)
#include <dlfcn.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#endif

typedef struct CynaTrackedAlloc CynaTrackedAlloc;
struct CynaTrackedAlloc {
    void *ptr;
    void *raw_ptr;
    size_t size;
    const char *site_file;
    int64_t site_line;
    const char *site_kind;
    void *caller;
    CynaTrackedAlloc *next;
};

typedef struct {
    const char *site_file;
    int64_t site_line;
    const char *site_kind;
    void *caller;
    size_t size;
    int64_t count;
    size_t bytes;
    void *sample_ptr;
} CynaLeakSummary;

typedef struct {
    void *ptr;
    size_t size;
    const char *site_file;
    int64_t site_line;
    const char *site_kind;
    void *alloc_caller;
    void *free_caller;
} CynaFreedAlloc;

typedef struct {
    unsigned char *start;
    unsigned char *cursor;
    unsigned char *end;
} CynaBumpAllocatorState;

#ifndef CYNA_FREESTANDING
static void *cyna_libc_alloc(void *ctx, size_t size) {
    (void)ctx;
    return malloc(size);
}

static void *cyna_libc_realloc(void *ctx, void *ptr, size_t size) {
    (void)ctx;
    return realloc(ptr, size);
}

static void cyna_libc_free(void *ctx, void *ptr) {
    (void)ctx;
    free(ptr);
}
#endif

static CynaTrackedAlloc *cyna_tracked_allocs = NULL;
static int64_t cyna_tracked_alloc_count = 0;
static size_t cyna_tracked_alloc_bytes = 0;
static int64_t cyna_total_alloc_count = 0;
static size_t cyna_total_alloc_bytes = 0;
static int64_t cyna_total_free_count = 0;
static size_t cyna_total_free_bytes = 0;
static CynaFreedAlloc cyna_freed_allocs[256];
static size_t cyna_freed_alloc_next = 0;
enum {
    CYNA_MEMORY_MODE_UNSET = -1,
    CYNA_MEMORY_MODE_NORMAL = 0,
    CYNA_MEMORY_MODE_DIAGNOSTICS = 1,
    CYNA_MEMORY_MODE_COUNTING = 2,
};
static int cyna_memory_mode = CYNA_MEMORY_MODE_UNSET;
static CynaWriterWriteFn cyna_writer_write = NULL;
static void *cyna_writer_ctx = NULL;
static CynaWriterWriteFn cyna_stderr_writer_write = NULL;
static void *cyna_stderr_writer_ctx = NULL;
static CynaReaderReadFn cyna_stdin_reader_read = NULL;
static void *cyna_stdin_reader_ctx = NULL;
static CynaBumpAllocatorState cyna_bump_allocator_state = { NULL, NULL, NULL };
#ifdef CYNA_FREESTANDING
static CynaAllocator cyna_root_allocator = { NULL, NULL, NULL, NULL };
#else
static CynaAllocator cyna_root_allocator = { NULL, cyna_libc_alloc, cyna_libc_realloc, cyna_libc_free };
#endif

typedef struct {
    uint64_t magic;
    size_t size;
} CynaAllocHeader;

static const uint64_t cyna_alloc_head_magic = 0xc1a7a110ca11ab1eULL;
static const uint64_t cyna_alloc_tail_magic = 0xe11d1eacca11a7c1ULL;

uint8_t cyna_string_eq(const char *lhs_ptr, int64_t lhs_len, const char *rhs_ptr, int64_t rhs_len);
uint8_t cyna_string_starts_with(const char *string_ptr, int64_t string_len, const char *prefix_ptr, int64_t prefix_len);
uint8_t cyna_string_ends_with(const char *string_ptr, int64_t string_len, const char *suffix_ptr, int64_t suffix_len);
uint8_t cyna_string_contains(const char *string_ptr, int64_t string_len, const char *needle_ptr, int64_t needle_len);
CynaOptionalI64 cyna_string_find(const char *string_ptr, int64_t string_len, const char *needle_ptr, int64_t needle_len);
CynaOptionalI64 cyna_string_rfind(const char *string_ptr, int64_t string_len, const char *needle_ptr, int64_t needle_len);
CynaString cyna_string_slice(CynaString value, int64_t start, int64_t end);
static CynaDense *cyna_dense_core_copy(void *list_ptr, const CynaTypeDesc *elem);
static void cyna_dense_core_drop(void *list_ptr, const CynaTypeDesc *elem);
static CynaTrackedAlloc *cyna_track_alloc_find(void *ptr, CynaTrackedAlloc **prev_out);
static void cyna_track_alloc_check_all(void);
static int cyna_rt_leak_check_suppressed = 0;

static int cyna_rt_memory_mode(void) {
#ifdef CYNA_FREESTANDING
    return CYNA_MEMORY_MODE_DIAGNOSTICS;
#else
    if (cyna_memory_mode < CYNA_MEMORY_MODE_NORMAL) {
        const char *leak_value = getenv("CYNA_LEAK_DIAGNOSTICS");
        const char *stats_value = getenv("CYNA_ALLOC_STATS");
        const int leak_enabled = leak_value != NULL && leak_value[0] != '\0' && leak_value[0] != '0';
        const int stats_enabled = stats_value != NULL && stats_value[0] != '\0' && stats_value[0] != '0';
        cyna_memory_mode = (leak_enabled || stats_enabled)
            ? CYNA_MEMORY_MODE_DIAGNOSTICS
            : CYNA_MEMORY_MODE_NORMAL;
    }
    return cyna_memory_mode;
#endif
}

static int cyna_rt_memory_diagnostics_enabled(void) {
    return cyna_rt_memory_mode() == CYNA_MEMORY_MODE_DIAGNOSTICS;
}

typedef struct {
    CynaString name;
    int32_t kind;
} CynaStdFsRawDirEntry;

static void cyna_abort(void) {
#ifdef CYNA_FREESTANDING
    for (;;) {
    }
#else
    abort();
#endif
}

void cyna_rt_abort(void) {
    cyna_abort();
}

void cyna_rt_language_fail(void) {
    cyna_rt_leak_check_suppressed = 1;
#ifdef CYNA_FREESTANDING
    cyna_abort();
#else
    exit(101);
#endif
}

void cyna_rt_assert_fail(void) {
#ifdef CYNA_FREESTANDING
    cyna_rt_writer_write("cyna runtime check failed\n", 26);
#else
    fputs("cyna runtime check failed\n", stderr);
    fflush(stderr);
#endif
    cyna_rt_language_fail();
}

void cyna_rt_assertion_fail(void) {
#ifdef CYNA_FREESTANDING
    cyna_rt_writer_write("cyna assertion failed\n", 22);
#else
    fputs("cyna assertion failed\n", stderr);
    fflush(stderr);
#endif
    cyna_rt_language_fail();
}

void cyna_rt_overflow_fail(void) {
#ifdef CYNA_FREESTANDING
    cyna_rt_writer_write("cyna integer overflow\n", 22);
#else
    fputs("cyna integer overflow\n", stderr);
    fflush(stderr);
#endif
    cyna_rt_language_fail();
}

void cyna_rt_division_by_zero_fail(void) {
#ifdef CYNA_FREESTANDING
    cyna_rt_writer_write("cyna integer division by zero\n", 30);
#else
    fputs("cyna integer division by zero\n", stderr);
    fflush(stderr);
#endif
    cyna_rt_language_fail();
}

void cyna_rt_bounds_fail(int64_t index, int64_t length) {
#ifdef CYNA_FREESTANDING
    (void)index;
    (void)length;
    cyna_rt_writer_write("cyna index out of bounds\n", 25);
#else
    fprintf(stderr, "cyna index out of bounds: index=%lld length=%lld\n", (long long)index, (long long)length);
    fflush(stderr);
#endif
    cyna_rt_language_fail();
}

void cyna_rt_slice_swap(void *data, int64_t length, int64_t left, int64_t right, const CynaTypeDesc *desc) {
    if (left < 0 || left >= length) cyna_rt_bounds_fail(left, length);
    if (right < 0 || right >= length) cyna_rt_bounds_fail(right, length);
    if (desc == NULL || desc->size < 0) cyna_abort();
    if (left == right || desc->size == 0) return;
    if (data == NULL) cyna_abort();
    const size_t size = (size_t)desc->size;
    if (size > ((size_t)-1) / (size_t)length) cyna_abort();
    unsigned char *a = (unsigned char *)data + (size_t)left * size;
    unsigned char *b = (unsigned char *)data + (size_t)right * size;
    for (size_t offset = 0; offset < size; offset += 1) {
        const unsigned char byte = a[offset];
        a[offset] = b[offset];
        b[offset] = byte;
    }
}

void cyna_rt_capacity_fail(int64_t requested, int64_t capacity) {
#ifdef CYNA_FREESTANDING
    (void)requested;
    (void)capacity;
    cyna_rt_writer_write("cyna capacity check failed\n", 27);
#else
    fprintf(stderr, "cyna capacity check failed: requested=%lld capacity=%lld\n", (long long)requested, (long long)capacity);
    fflush(stderr);
#endif
    cyna_rt_language_fail();
}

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

static CynaResultSizeIoError cyna_io_size_ok(size_t value) {
    return (CynaResultSizeIoError){ .is_ok = 0, .ok = value, .err = 0 };
}

static CynaResultSizeIoError cyna_io_size_err(int32_t error) {
    return (CynaResultSizeIoError){ .is_ok = 1, .ok = 0, .err = error };
}

static CynaResultVoidIoError cyna_io_void_result(int32_t error) {
    return (CynaResultVoidIoError){ .is_ok = (uint8_t)(error != 0), .ok = 0, .err = error };
}

static uint8_t cyna_root_allocator_is_installed(void) {
    return (cyna_root_allocator.alloc != NULL &&
        cyna_root_allocator.realloc != NULL &&
        cyna_root_allocator.free != NULL) ? 1 : 0;
}

static size_t cyna_align_up_size(size_t value, size_t alignment) {
    const size_t mask = alignment - 1u;
    return (value + mask) & ~mask;
}

static void *cyna_bump_alloc(void *ctx, size_t size) {
    CynaBumpAllocatorState *state = (CynaBumpAllocatorState *)ctx;
    if (state == NULL || state->cursor == NULL || state->end == NULL) return NULL;
    const size_t cursor_value = (size_t)(uintptr_t)state->cursor;
    const size_t aligned_value = cyna_align_up_size(cursor_value, sizeof(void *));
    unsigned char *aligned = (unsigned char *)(uintptr_t)aligned_value;
    if (aligned > state->end) return NULL;
    if (size > (size_t)(state->end - aligned)) return NULL;
    state->cursor = aligned + size;
    return aligned;
}

static void *cyna_bump_realloc(void *ctx, void *ptr, size_t size) {
    CynaTrackedAlloc *entry;
    unsigned char *bytes;
    void *new_ptr;
    size_t old_size;
    CynaBumpAllocatorState *state = (CynaBumpAllocatorState *)ctx;
    if (ptr == NULL) return cyna_bump_alloc(ctx, size);
    if (state == NULL || state->cursor == NULL || state->end == NULL) return NULL;
    entry = cyna_track_alloc_find(ptr, NULL);
    if (entry == NULL) return NULL;
    old_size = entry->size;
    if (size <= old_size) return ptr;
    bytes = (unsigned char *)ptr;
    if (bytes + old_size == state->cursor) {
        if (size > (size_t)(state->end - bytes)) return NULL;
        state->cursor = bytes + size;
        return ptr;
    }
    new_ptr = cyna_bump_alloc(ctx, size);
    if (new_ptr == NULL) return NULL;
    memcpy(new_ptr, ptr, old_size);
    return new_ptr;
}

static void cyna_bump_free(void *ctx, void *ptr) {
    (void)ctx;
    (void)ptr;
}

static void *cyna_root_alloc(size_t size) {
    if (!cyna_root_allocator_is_installed()) cyna_abort();
    return cyna_root_allocator.alloc(cyna_root_allocator.ctx, size);
}

static void *cyna_root_realloc(void *ptr, size_t size) {
    if (!cyna_root_allocator_is_installed()) cyna_abort();
    return cyna_root_allocator.realloc(cyna_root_allocator.ctx, ptr, size);
}

static void cyna_root_free(void *ptr) {
    if (!cyna_root_allocator_is_installed()) cyna_abort();
    cyna_root_allocator.free(cyna_root_allocator.ctx, ptr);
}

void cyna_rt_install_root_allocator(CynaAllocator allocator) {
    if (allocator.alloc == NULL || allocator.realloc == NULL || allocator.free == NULL) cyna_abort();
    cyna_root_allocator = allocator;
}

void cyna_rt_init_bump_root_allocator(void *start, size_t size) {
    unsigned char *bytes = (unsigned char *)start;
    if (bytes == NULL && size != 0) cyna_abort();
    cyna_bump_allocator_state.start = bytes;
    cyna_bump_allocator_state.cursor = bytes;
    cyna_bump_allocator_state.end = bytes + size;
    cyna_rt_install_root_allocator((CynaAllocator){
        .ctx = &cyna_bump_allocator_state,
        .alloc = cyna_bump_alloc,
        .realloc = cyna_bump_realloc,
        .free = cyna_bump_free,
    });
}

void cyna_rt_clear_root_allocator(void) {
    cyna_root_allocator.ctx = NULL;
    cyna_root_allocator.alloc = NULL;
    cyna_root_allocator.realloc = NULL;
    cyna_root_allocator.free = NULL;
    cyna_bump_allocator_state.start = NULL;
    cyna_bump_allocator_state.cursor = NULL;
    cyna_bump_allocator_state.end = NULL;
}

uint8_t cyna_rt_has_root_allocator(void) {
    return cyna_root_allocator_is_installed();
}

void cyna_std_io_install_stdout_writer(CynaWriterWriteFn write_fn, void *ctx) {
    cyna_writer_write = write_fn;
    cyna_writer_ctx = ctx;
}

void cyna_std_io_clear_stdout_writer(void) {
    cyna_writer_write = NULL;
    cyna_writer_ctx = NULL;
}

void cyna_std_io_install_stderr_writer(CynaWriterWriteFn write_fn, void *ctx) {
    cyna_stderr_writer_write = write_fn;
    cyna_stderr_writer_ctx = ctx;
}

void cyna_std_io_clear_stderr_writer(void) {
    cyna_stderr_writer_write = NULL;
    cyna_stderr_writer_ctx = NULL;
}

void cyna_std_io_install_stdin_reader(CynaReaderReadFn read_fn, void *ctx) {
    cyna_stdin_reader_read = read_fn;
    cyna_stdin_reader_ctx = ctx;
}

void cyna_std_io_clear_stdin_reader(void) {
    cyna_stdin_reader_read = NULL;
    cyna_stdin_reader_ctx = NULL;
}

CynaResultSizeIoError cyna_std_io_read_channel_raw(uint8_t channel, CynaBytes dest) {
    if (channel != 0 || dest.len < 0 || (dest.ptr == NULL && dest.len != 0)) return cyna_io_size_err(3);
    if (dest.len == 0) return cyna_io_size_ok(0);
    if (cyna_stdin_reader_read != NULL) {
        const int64_t count = cyna_stdin_reader_read((char *)dest.ptr, dest.len, cyna_stdin_reader_ctx);
        if (count < 0) return cyna_io_size_err(0);
        if (count > dest.len) return cyna_io_size_err(3);
        return cyna_io_size_ok((size_t)count);
    }
#ifdef CYNA_FREESTANDING
    return cyna_io_size_err(5);
#else
    const size_t count = fread(dest.ptr, 1, (size_t)dest.len, stdin);
    if (count == 0 && ferror(stdin)) return cyna_io_size_err(0);
    return cyna_io_size_ok(count);
#endif
}

CynaResultSizeIoError cyna_std_io_write_channel_raw(uint8_t channel, CynaBytes data) {
    if ((channel != 1 && channel != 2) || data.len < 0 || (data.ptr == NULL && data.len != 0)) return cyna_io_size_err(3);
    if (data.len == 0) return cyna_io_size_ok(0);
    const CynaWriterWriteFn write_fn = channel == 1 ? cyna_writer_write : cyna_stderr_writer_write;
    void *ctx = channel == 1 ? cyna_writer_ctx : cyna_stderr_writer_ctx;
    if (write_fn != NULL) {
        const int64_t count = write_fn((const char *)data.ptr, data.len, ctx);
        if (count < 0) return cyna_io_size_err(1);
        if (count > data.len) return cyna_io_size_err(3);
        return cyna_io_size_ok((size_t)count);
    }
#ifdef CYNA_FREESTANDING
    return cyna_io_size_err(5);
#else
    FILE *file = channel == 1 ? stdout : stderr;
    const size_t count = fwrite(data.ptr, 1, (size_t)data.len, file);
    if (count == 0 && ferror(file)) return cyna_io_size_err(1);
    return cyna_io_size_ok(count);
#endif
}

CynaResultVoidIoError cyna_std_io_flush_channel_raw(uint8_t channel) {
    if (channel != 1 && channel != 2) return cyna_io_void_result(3);
    if ((channel == 1 ? cyna_writer_write : cyna_stderr_writer_write) != NULL) return cyna_io_void_result(0);
#ifdef CYNA_FREESTANDING
    return cyna_io_void_result(5);
#else
    return cyna_io_void_result(fflush(channel == 1 ? stdout : stderr) == 0 ? 0 : 1);
#endif
}

static void cyna_rt_channel_print(uint8_t channel, const char *ptr, int64_t len) {
    if (len < 0 || (ptr == NULL && len != 0)) cyna_abort();
    int64_t offset = 0;
    while (offset < len) {
        const CynaBytes remaining = { .ptr = (unsigned char *)(ptr + offset), .len = len - offset };
        const CynaResultSizeIoError result = cyna_std_io_write_channel_raw(channel, remaining);
        if (result.is_ok || result.ok == 0) cyna_rt_language_fail();
        offset += (int64_t)result.ok;
    }
    if (cyna_std_io_flush_channel_raw(channel).is_ok) cyna_rt_language_fail();
}

void cyna_rt_writer_write(const char *ptr, int64_t len) {
    cyna_rt_channel_print(1, ptr, len);
}

void cyna_rt_stderr_write(const char *ptr, int64_t len) {
    cyna_rt_channel_print(2, ptr, len);
}

static size_t cyna_tracked_raw_size(size_t size) {
    if (size > ((size_t)-1) - sizeof(CynaAllocHeader) - sizeof(uint64_t)) cyna_abort();
    return sizeof(CynaAllocHeader) + size + sizeof(uint64_t);
}

static void cyna_alloc_write_guards(void *raw_ptr, size_t size) {
    CynaAllocHeader *header = (CynaAllocHeader *)raw_ptr;
    unsigned char *user = ((unsigned char *)raw_ptr) + sizeof(CynaAllocHeader);
    header->magic = cyna_alloc_head_magic;
    header->size = size;
    memcpy(user + size, &cyna_alloc_tail_magic, sizeof(cyna_alloc_tail_magic));
}

static void *cyna_alloc_user_ptr(void *raw_ptr) {
    return ((unsigned char *)raw_ptr) + sizeof(CynaAllocHeader);
}

static int cyna_alloc_guards_ok(const CynaTrackedAlloc *entry) {
    if (entry == NULL || entry->raw_ptr == NULL || entry->ptr == NULL) return 0;
    const CynaAllocHeader *header = (const CynaAllocHeader *)entry->raw_ptr;
    const unsigned char *user = ((const unsigned char *)entry->raw_ptr) + sizeof(CynaAllocHeader);
    uint64_t tail = 0;
    memcpy(&tail, user + entry->size, sizeof(tail));
    return header->magic == cyna_alloc_head_magic &&
        header->size == entry->size &&
        tail == cyna_alloc_tail_magic &&
        entry->ptr == user;
}

static void cyna_record_freed_alloc(const CynaTrackedAlloc *entry, void *free_caller) {
    if (entry == NULL) return;
    CynaFreedAlloc *slot = &cyna_freed_allocs[cyna_freed_alloc_next % (sizeof(cyna_freed_allocs) / sizeof(cyna_freed_allocs[0]))];
    slot->ptr = entry->ptr;
    slot->size = entry->size;
    slot->site_file = entry->site_file;
    slot->site_line = entry->site_line;
    slot->site_kind = entry->site_kind;
    slot->alloc_caller = entry->caller;
    slot->free_caller = free_caller;
    cyna_freed_alloc_next += 1;
}

static const CynaFreedAlloc *cyna_find_recent_freed_alloc(void *ptr) {
    size_t count = cyna_freed_alloc_next;
    const size_t cap = sizeof(cyna_freed_allocs) / sizeof(cyna_freed_allocs[0]);
    if (count > cap) count = cap;
    for (size_t i = 0; i < count; i += 1) {
        const size_t index = (cyna_freed_alloc_next - 1 - i) % cap;
        const CynaFreedAlloc *freed = &cyna_freed_allocs[index];
        if (freed->ptr == ptr) return freed;
    }
    return NULL;
}

#ifndef CYNA_FREESTANDING
static void cyna_report_symbol(const char *label, void *addr) {
#ifndef _WIN32
    Dl_info info;
    if (addr != NULL && dladdr(addr, &info) != 0 && info.dli_sname != NULL) {
        fprintf(stderr, "  %s=%p <%s+%td>\n",
            label,
            addr,
            info.dli_sname,
            (ptrdiff_t)((const char *)addr - (const char *)info.dli_saddr));
        return;
    }
#endif
    fprintf(stderr, "  %s=%p\n", label, addr);
}
#endif

__attribute__((noinline))
void cyna_report_guard_failure(const CynaTrackedAlloc *entry) {
#ifdef CYNA_FREESTANDING
    (void)entry;
#else
    fprintf(stderr, "cyna runtime allocation guard check failed\n");
    if (entry != NULL) {
        uint64_t head = 0;
        size_t header_size = 0;
        uint64_t tail = 0;
        const unsigned char *user = NULL;
        if (entry->raw_ptr != NULL) {
            const CynaAllocHeader *header = (const CynaAllocHeader *)entry->raw_ptr;
            user = ((const unsigned char *)entry->raw_ptr) + sizeof(CynaAllocHeader);
            head = header->magic;
            header_size = header->size;
            memcpy(&tail, user + entry->size, sizeof(tail));
        }
        fprintf(stderr, "  ptr=%p size=%zu kind=%s site=%s:%lld caller=%p\n",
            entry->ptr,
            entry->size,
            entry->site_kind == NULL ? "<unknown>" : entry->site_kind,
            entry->site_file == NULL ? "<unknown>" : entry->site_file,
            (long long)entry->site_line,
            entry->caller);
        fprintf(stderr, "  raw=%p expected_user=%p header_magic=0x%016llx expected=0x%016llx header_size=%zu tail_magic=0x%016llx expected=0x%016llx\n",
            entry->raw_ptr,
            user,
            (unsigned long long)head,
            (unsigned long long)cyna_alloc_head_magic,
            header_size,
            (unsigned long long)tail,
            (unsigned long long)cyna_alloc_tail_magic);
        cyna_report_symbol("alloc_caller", entry->caller);
    }
    fflush(stderr);
#endif
}

__attribute__((noinline))
void cyna_report_untracked_free(void *ptr) {
#ifdef CYNA_FREESTANDING
    (void)ptr;
#else
    fprintf(stderr, "cyna runtime untracked free\n");
    fprintf(stderr, "  ptr=%p\n", ptr);
    const CynaFreedAlloc *freed = cyna_find_recent_freed_alloc(ptr);
    if (freed != NULL) {
        fprintf(stderr, "  recently_freed size=%zu kind=%s site=%s:%lld alloc_caller=%p free_caller=%p\n",
            freed->size,
            freed->site_kind == NULL ? "<unknown>" : freed->site_kind,
            freed->site_file == NULL ? "<unknown>" : freed->site_file,
            (long long)freed->site_line,
            freed->alloc_caller,
            freed->free_caller);
        cyna_report_symbol("recent_alloc_caller", freed->alloc_caller);
        cyna_report_symbol("recent_free_caller", freed->free_caller);
    }
    fflush(stderr);
#endif
}

static void cyna_track_alloc_check_all(void) {
    CynaTrackedAlloc *entry = cyna_tracked_allocs;
    while (entry != NULL) {
        if (!cyna_alloc_guards_ok(entry)) {
            cyna_report_guard_failure(entry);
            cyna_abort();
        }
        entry = entry->next;
    }
}

static void cyna_track_alloc_add(void *ptr, void *raw_ptr, size_t size, const char *site_file, int64_t site_line, const char *site_kind, void *caller) {
    if (ptr == NULL) return;
    CynaTrackedAlloc *entry = (CynaTrackedAlloc *)cyna_root_alloc(sizeof(CynaTrackedAlloc));
    if (entry == NULL) cyna_abort();
    entry->ptr = ptr;
    entry->raw_ptr = raw_ptr;
    entry->size = size;
    entry->site_file = site_file;
    entry->site_line = site_line;
    entry->site_kind = site_kind;
    entry->caller = caller;
    entry->next = cyna_tracked_allocs;
    cyna_tracked_allocs = entry;
    cyna_tracked_alloc_count += 1;
    cyna_tracked_alloc_bytes += size;
    cyna_total_alloc_count += 1;
    cyna_total_alloc_bytes += size;
}

static CynaTrackedAlloc *cyna_track_alloc_find(void *ptr, CynaTrackedAlloc **prev_out) {
    CynaTrackedAlloc *prev = NULL;
    CynaTrackedAlloc *current = cyna_tracked_allocs;
    while (current != NULL) {
        if (current->ptr == ptr) {
            if (prev_out != NULL) *prev_out = prev;
            return current;
        }
        prev = current;
        current = current->next;
    }
    return NULL;
}

static void cyna_track_alloc_remove(void *ptr) {
    if (ptr == NULL) return;
    CynaTrackedAlloc *prev = NULL;
    CynaTrackedAlloc *entry = cyna_track_alloc_find(ptr, &prev);
    if (entry == NULL) cyna_abort();
    if (!cyna_alloc_guards_ok(entry)) {
        cyna_report_guard_failure(entry);
        cyna_abort();
    }
    if (prev == NULL) {
        cyna_tracked_allocs = entry->next;
    } else {
        prev->next = entry->next;
    }
    cyna_tracked_alloc_count -= 1;
    cyna_tracked_alloc_bytes -= entry->size;
    cyna_total_free_count += 1;
    cyna_total_free_bytes += entry->size;
    cyna_root_free(entry);
}

static void *cyna_try_malloc_site(size_t size, const char *site_file, int64_t site_line, const char *site_kind, void *caller) {
    if (!cyna_root_allocator_is_installed()) return NULL;
    const int memory_mode = cyna_rt_memory_mode();
    if (memory_mode == CYNA_MEMORY_MODE_NORMAL) return cyna_root_alloc(size);
    if (memory_mode == CYNA_MEMORY_MODE_COUNTING) {
        void *ptr = cyna_root_alloc(size);
        if (ptr != NULL) {
            cyna_total_alloc_count += 1;
            cyna_total_alloc_bytes += size;
        }
        return ptr;
    }
    void *raw_ptr = cyna_root_alloc(cyna_tracked_raw_size(size));
    if (raw_ptr == NULL) return NULL;
    CynaTrackedAlloc *entry = (CynaTrackedAlloc *)cyna_root_alloc(sizeof(CynaTrackedAlloc));
    if (entry == NULL) {
        cyna_root_free(raw_ptr);
        return NULL;
    }
    cyna_alloc_write_guards(raw_ptr, size);
    void *ptr = cyna_alloc_user_ptr(raw_ptr);
    entry->ptr = ptr;
    entry->raw_ptr = raw_ptr;
    entry->size = size;
    entry->site_file = site_file;
    entry->site_line = site_line;
    entry->site_kind = site_kind;
    entry->caller = caller;
    entry->next = cyna_tracked_allocs;
    cyna_tracked_allocs = entry;
    cyna_tracked_alloc_count += 1;
    cyna_tracked_alloc_bytes += size;
    cyna_total_alloc_count += 1;
    cyna_total_alloc_bytes += size;
    return ptr;
}

static void *cyna_xmalloc_site(size_t size, const char *site_file, int64_t site_line, const char *site_kind, void *caller) {
    const int memory_mode = cyna_rt_memory_mode();
    if (memory_mode == CYNA_MEMORY_MODE_NORMAL) {
        (void)site_file;
        (void)site_line;
        (void)site_kind;
        (void)caller;
        void *ptr = cyna_root_alloc(size);
        if (ptr == NULL) cyna_abort();
        return ptr;
    }
    if (memory_mode == CYNA_MEMORY_MODE_COUNTING) {
        (void)site_file;
        (void)site_line;
        (void)site_kind;
        (void)caller;
        void *ptr = cyna_root_alloc(size);
        if (ptr == NULL) cyna_abort();
        cyna_total_alloc_count += 1;
        cyna_total_alloc_bytes += size;
        return ptr;
    }
    void *raw_ptr = cyna_root_alloc(cyna_tracked_raw_size(size));
    if (raw_ptr == NULL) cyna_abort();
    cyna_alloc_write_guards(raw_ptr, size);
    void *ptr = cyna_alloc_user_ptr(raw_ptr);
    cyna_track_alloc_add(ptr, raw_ptr, size, site_file, site_line, site_kind, caller);
    return ptr;
}

static void *cyna_xrealloc_site(void *ptr, size_t size, const char *site_file, int64_t site_line, const char *site_kind, void *caller) {
    if (ptr == NULL) return cyna_xmalloc_site(size, site_file, site_line, site_kind, caller);
    const int memory_mode = cyna_rt_memory_mode();
    if (memory_mode == CYNA_MEMORY_MODE_NORMAL) {
        (void)site_file;
        (void)site_line;
        (void)site_kind;
        (void)caller;
        void *out = cyna_root_realloc(ptr, size);
        if (out == NULL) cyna_abort();
        return out;
    }
    if (memory_mode == CYNA_MEMORY_MODE_COUNTING) {
        (void)site_file;
        (void)site_line;
        (void)site_kind;
        (void)caller;
        void *out = cyna_root_realloc(ptr, size);
        if (out == NULL) cyna_abort();
        cyna_total_alloc_count += 1;
        cyna_total_alloc_bytes += size;
        return out;
    }
    CynaTrackedAlloc *entry = cyna_track_alloc_find(ptr, NULL);
    if (entry == NULL) cyna_abort();
    if (!cyna_alloc_guards_ok(entry)) {
        cyna_report_guard_failure(entry);
        cyna_abort();
    }
    void *out_raw = cyna_root_realloc(entry->raw_ptr, cyna_tracked_raw_size(size));
    if (out_raw == NULL) cyna_abort();
    cyna_tracked_alloc_bytes -= entry->size;
    cyna_alloc_write_guards(out_raw, size);
    void *out = cyna_alloc_user_ptr(out_raw);
    entry->raw_ptr = out_raw;
    entry->ptr = out;
    entry->size = size;
    entry->site_file = site_file;
    entry->site_line = site_line;
    entry->site_kind = site_kind;
    entry->caller = caller;
    cyna_total_alloc_count += 1;
    cyna_total_alloc_bytes += size;
    cyna_tracked_alloc_bytes += size;
    return out;
}

static void cyna_xfree(void *ptr) {
    if (ptr == NULL) return;
    if (cyna_rt_memory_mode() != CYNA_MEMORY_MODE_DIAGNOSTICS) {
        cyna_root_free(ptr);
        return;
    }
    CynaTrackedAlloc *entry = cyna_track_alloc_find(ptr, NULL);
    if (entry == NULL) {
        cyna_report_untracked_free(ptr);
        cyna_abort();
    }
    void *raw_ptr = entry->raw_ptr;
    cyna_record_freed_alloc(entry, __builtin_return_address(0));
    cyna_track_alloc_remove(ptr);
    cyna_root_free(raw_ptr);
}

void *cyna_rt_tracked_alloc(size_t size) {
    return cyna_xmalloc_site(size, "<unknown>", 0, "runtime.alloc", __builtin_return_address(0));
}

void *cyna_rt_tracked_realloc(void *ptr, size_t size) {
    return cyna_xrealloc_site(ptr, size, "<unknown>", 0, "runtime.realloc", __builtin_return_address(0));
}

void *cyna_rt_tracked_alloc_site(size_t size, const char *site_file, int64_t site_line, const char *site_kind) {
    return cyna_xmalloc_site(size, site_file, site_line, site_kind, __builtin_return_address(0));
}

void *cyna_rt_tracked_realloc_site(void *ptr, size_t size, const char *site_file, int64_t site_line, const char *site_kind) {
    return cyna_xrealloc_site(ptr, size, site_file, site_line, site_kind, __builtin_return_address(0));
}

void cyna_rt_tracked_free(void *ptr) {
    cyna_xfree(ptr);
}

int64_t cyna_rt_live_allocation_count(void) {
    if (!cyna_rt_memory_diagnostics_enabled()) return 0;
    return cyna_tracked_alloc_count;
}

void cyna_rt_begin_alloc_counting(void) {
    if (cyna_rt_memory_mode() == CYNA_MEMORY_MODE_NORMAL) {
        cyna_memory_mode = CYNA_MEMORY_MODE_COUNTING;
    }
}

int64_t cyna_rt_total_allocation_count(void) {
    return cyna_total_alloc_count;
}

static void cyna_rt_print_alloc_stats(void) {
#ifndef CYNA_FREESTANDING
    const char *value = getenv("CYNA_ALLOC_STATS");
    if (value == NULL || value[0] == '\0' || value[0] == '0') return;
    fprintf(stderr,
        "cyna-alloc-stats allocations=%lld bytes=%zu frees=%lld freed_bytes=%zu live=%lld live_bytes=%zu\n",
        (long long)cyna_total_alloc_count,
        cyna_total_alloc_bytes,
        (long long)cyna_total_free_count,
        cyna_total_free_bytes,
        (long long)cyna_tracked_alloc_count,
        cyna_tracked_alloc_bytes);
    fflush(stderr);
#endif
}

#ifndef CYNA_FREESTANDING
__attribute__((constructor))
static void cyna_rt_register_alloc_stats(void) {
    const char *value = getenv("CYNA_ALLOC_STATS");
    if (value == NULL || value[0] == '\0' || value[0] == '0') return;
    atexit(cyna_rt_print_alloc_stats);
}
#endif

#ifndef CYNA_FREESTANDING
static int cyna_leak_site_matches(const CynaLeakSummary *summary, const CynaTrackedAlloc *entry) {
    return summary->size == entry->size &&
        summary->site_line == entry->site_line &&
        summary->site_file == entry->site_file &&
        summary->site_kind == entry->site_kind &&
        summary->caller == entry->caller;
}

static void cyna_leak_summary_add(CynaLeakSummary *summaries, size_t *summary_count, size_t summary_cap, const CynaTrackedAlloc *entry) {
    size_t i;
    for (i = 0; i < *summary_count; i += 1) {
        if (cyna_leak_site_matches(&summaries[i], entry)) {
            summaries[i].count += 1;
            summaries[i].bytes += entry->size;
            return;
        }
    }
    if (*summary_count >= summary_cap) return;
    summaries[*summary_count] = (CynaLeakSummary){
        .site_file = entry->site_file,
        .site_line = entry->site_line,
        .site_kind = entry->site_kind,
        .caller = entry->caller,
        .size = entry->size,
        .count = 1,
        .bytes = entry->size,
        .sample_ptr = entry->ptr,
    };
    *summary_count += 1;
}

static void cyna_leak_summaries_sort(CynaLeakSummary *summaries, size_t summary_count) {
    size_t i;
    for (i = 1; i < summary_count; i += 1) {
        CynaLeakSummary item = summaries[i];
        size_t j = i;
        while (j > 0 && summaries[j - 1].bytes < item.bytes) {
            summaries[j] = summaries[j - 1];
            j -= 1;
        }
        summaries[j] = item;
    }
}
#endif

void cyna_rt_assert_no_leaks(void) {
    if (cyna_rt_leak_check_suppressed) return;
    if (!cyna_rt_memory_diagnostics_enabled()) return;
    cyna_track_alloc_check_all();
    if (cyna_tracked_alloc_count == 0) return;
#ifdef CYNA_FREESTANDING
    cyna_rt_writer_write("cyna runtime leak check failed\n", 31);
#else
    fprintf(stderr, "cyna runtime leak check failed: %lld live allocation(s), %zu live byte(s)\n",
        (long long)cyna_tracked_alloc_count, cyna_tracked_alloc_bytes);
    CynaLeakSummary summaries[64];
    size_t summary_count = 0;
    size_t printed = 0;
    for (CynaTrackedAlloc *entry = cyna_tracked_allocs; entry != NULL; entry = entry->next) {
        cyna_leak_summary_add(summaries, &summary_count, 64, entry);
    }
    cyna_leak_summaries_sort(summaries, summary_count);
    fprintf(stderr, "  leak groups by allocation site:\n");
    for (size_t i = 0; i < summary_count; i += 1) {
        fprintf(stderr, "    count=%lld bytes=%zu size=%zu kind=%s site=%s:%lld caller=%p sample=%p\n",
            (long long)summaries[i].count,
            summaries[i].bytes,
            summaries[i].size,
            summaries[i].site_kind == NULL ? "<unknown>" : summaries[i].site_kind,
            summaries[i].site_file == NULL ? "<unknown>" : summaries[i].site_file,
            (long long)summaries[i].site_line,
            summaries[i].caller,
            summaries[i].sample_ptr);
    }
    if (summary_count == 64) {
        fprintf(stderr, "    ... additional leak groups omitted ...\n");
    }
    fprintf(stderr, "  leaked allocation samples:\n");
    for (CynaTrackedAlloc *entry = cyna_tracked_allocs; entry != NULL; entry = entry->next) {
        if (printed >= 32) {
            fprintf(stderr, "    ... additional leaked allocations omitted ...\n");
            break;
        }
        fprintf(stderr, "    ptr=%p size=%zu kind=%s site=%s:%lld caller=%p\n",
            entry->ptr,
            entry->size,
            entry->site_kind == NULL ? "<unknown>" : entry->site_kind,
            entry->site_file == NULL ? "<unknown>" : entry->site_file,
            (long long)entry->site_line,
            entry->caller);
        printed += 1;
    }
    fflush(stderr);
#endif
    cyna_abort();
}

static void cyna_copy_i64(void *dst, const void *src, const CynaTypeDesc *desc) {
    (void)desc;
    memcpy(dst, src, sizeof(int64_t));
}

static void cyna_copy_f32(void *dst, const void *src, const CynaTypeDesc *desc) {
    (void)desc;
    memcpy(dst, src, sizeof(float));
}

static void cyna_copy_f64(void *dst, const void *src, const CynaTypeDesc *desc) {
    (void)desc;
    memcpy(dst, src, sizeof(double));
}

static void cyna_drop_noop(void *value, const CynaTypeDesc *desc) {
    (void)value;
    (void)desc;
}

static uint8_t cyna_eq_i64(const void *lhs, const void *rhs, const CynaTypeDesc *desc) {
    (void)desc;
    return (*(const int64_t *)lhs == *(const int64_t *)rhs) ? 1 : 0;
}

static uint8_t cyna_eq_f32(const void *lhs, const void *rhs, const CynaTypeDesc *desc) {
    (void)desc;
    return (*(const float *)lhs == *(const float *)rhs) ? 1 : 0;
}

static uint8_t cyna_eq_f64(const void *lhs, const void *rhs, const CynaTypeDesc *desc) {
    (void)desc;
    return (*(const double *)lhs == *(const double *)rhs) ? 1 : 0;
}

static uint64_t cyna_hash_i64(const void *value, const CynaTypeDesc *desc) {
    (void)desc;
    uint64_t v = (uint64_t)*(const int64_t *)value;
    v ^= v >> 33;
    v *= 0xff51afd7ed558ccdULL;
    v ^= v >> 33;
    v *= 0xc4ceb9fe1a85ec53ULL;
    v ^= v >> 33;
    return v;
}

static void cyna_copy_bool(void *dst, const void *src, const CynaTypeDesc *desc) {
    (void)desc;
    memcpy(dst, src, 1);
}

static uint8_t cyna_eq_bool(const void *lhs, const void *rhs, const CynaTypeDesc *desc) {
    (void)desc;
    return (*(const uint8_t *)lhs == *(const uint8_t *)rhs) ? 1 : 0;
}

static uint64_t cyna_hash_bool(const void *value, const CynaTypeDesc *desc) {
    (void)desc;
    return *(const uint8_t *)value ? 1u : 0u;
}

static void cyna_copy_u8(void *dst, const void *src, const CynaTypeDesc *desc) {
    (void)desc;
    memcpy(dst, src, 1);
}

static uint8_t cyna_eq_u8(const void *lhs, const void *rhs, const CynaTypeDesc *desc) {
    (void)desc;
    return (*(const uint8_t *)lhs == *(const uint8_t *)rhs) ? 1 : 0;
}

static uint64_t cyna_hash_u8(const void *value, const CynaTypeDesc *desc) {
    (void)desc;
    return (uint64_t)*(const uint8_t *)value;
}

static void cyna_copy_i32(void *dst, const void *src, const CynaTypeDesc *desc) {
    (void)desc;
    memcpy(dst, src, sizeof(int32_t));
}

static uint8_t cyna_eq_i32(const void *lhs, const void *rhs, const CynaTypeDesc *desc) {
    (void)desc;
    return (*(const int32_t *)lhs == *(const int32_t *)rhs) ? 1 : 0;
}

static uint64_t cyna_hash_i32(const void *value, const CynaTypeDesc *desc) {
    (void)desc;
    uint64_t v = (uint32_t)*(const int32_t *)value;
    v ^= v >> 16;
    v *= 0x7feb352dU;
    v ^= v >> 15;
    v *= 0x846ca68bU;
    v ^= v >> 16;
    return v;
}

static uint64_t cyna_hash_f32(const void *value, const CynaTypeDesc *desc) {
    (void)desc;
    uint32_t bits;
    memcpy(&bits, value, sizeof(bits));
    uint64_t v = bits;
    v ^= v >> 16;
    v *= 0x7feb352dU;
    v ^= v >> 15;
    return v;
}

static uint64_t cyna_hash_f64(const void *value, const CynaTypeDesc *desc) {
    (void)desc;
    uint64_t bits;
    memcpy(&bits, value, sizeof(bits));
    bits ^= bits >> 33;
    bits *= 0xff51afd7ed558ccdULL;
    bits ^= bits >> 33;
    return bits;
}

static CynaString cyna_copy_string_value(CynaString value) {
    if (!cyna_string_is_owned(value)) return value;
    CynaStringShared *shared = cyna_string_shared_from_ptr(value.ptr);
    cyna_string_shared_retain(shared);
    return value;
}

static void cyna_drop_string_value(CynaString value) {
    if (!cyna_string_is_owned(value)) return;
    CynaStringShared *shared = cyna_string_shared_from_ptr(value.ptr);
    if (cyna_string_shared_release(shared)) cyna_xfree(shared);
}

static void cyna_copy_string(void *dst, const void *src, const CynaTypeDesc *desc) {
    (void)desc;
    *(CynaString *)dst = cyna_copy_string_value(*(const CynaString *)src);
}

static void cyna_drop_string(void *value, const CynaTypeDesc *desc) {
    (void)desc;
    cyna_drop_string_value(*(const CynaString *)value);
}

static uint8_t cyna_eq_string_desc(const void *lhs, const void *rhs, const CynaTypeDesc *desc) {
    (void)desc;
    const CynaString *a = (const CynaString *)lhs;
    const CynaString *b = (const CynaString *)rhs;
    return cyna_string_eq(a->ptr, a->len, b->ptr, b->len);
}

static uint64_t cyna_hash_string(const void *value, const CynaTypeDesc *desc) {
    (void)desc;
    const CynaString *s = (const CynaString *)value;
    uint64_t hash = 1469598103934665603ULL;
    const int64_t len = cyna_string_logical_len(*s);
    for (int64_t i = 0; i < len; i += 1) {
        hash ^= (uint8_t)s->ptr[i];
        hash *= 1099511628211ULL;
    }
    return hash;
}

const CynaTypeDesc cyna_desc_u8 = {
    1, 1, 0, cyna_copy_u8, cyna_drop_noop, cyna_eq_u8, cyna_hash_u8, NULL
};

const CynaTypeDesc cyna_desc_i32 = {
    sizeof(int32_t), sizeof(int32_t), 0, cyna_copy_i32, cyna_drop_noop, cyna_eq_i32, cyna_hash_i32, NULL
};

const CynaTypeDesc cyna_desc_i64 = {
    sizeof(int64_t), sizeof(int64_t), 0, cyna_copy_i64, cyna_drop_noop, cyna_eq_i64, cyna_hash_i64, NULL
};

static void cyna_copy_float16(void *dst, const void *src, const CynaTypeDesc *desc) {
    (void)desc;
    memcpy(dst, src, sizeof(uint16_t));
}

static uint16_t cyna_float16_bits(const void *value) {
    uint16_t bits;
    memcpy(&bits, value, sizeof(bits));
    return (bits & 0x7fff) ? bits : 0;
}

static uint8_t cyna_eq_float16(const void *lhs, const void *rhs, const CynaTypeDesc *desc) {
    uint16_t bits = cyna_float16_bits(lhs);
    uint16_t infinity = desc == &cyna_desc_f16 ? 0x7c00 : 0x7f80;
    return (bits & 0x7fff) <= infinity && bits == cyna_float16_bits(rhs);
}

static uint64_t cyna_hash_float16(const void *value, const CynaTypeDesc *desc) {
    (void)desc;
    return cyna_float16_bits(value);
}

const CynaTypeDesc cyna_desc_f16 = {
    2, 2, 0, cyna_copy_float16, cyna_drop_noop, cyna_eq_float16, cyna_hash_float16, NULL
};
const CynaTypeDesc cyna_desc_bf16 = {
    2, 2, 0, cyna_copy_float16, cyna_drop_noop, cyna_eq_float16, cyna_hash_float16, NULL
};

const CynaTypeDesc cyna_desc_f32 = {
    sizeof(float), sizeof(float), 0, cyna_copy_f32, cyna_drop_noop, cyna_eq_f32, cyna_hash_f32, NULL
};

const CynaTypeDesc cyna_desc_f64 = {
    sizeof(double), sizeof(double), 0, cyna_copy_f64, cyna_drop_noop, cyna_eq_f64, cyna_hash_f64, NULL
};

const CynaTypeDesc cyna_desc_bool = {
    1, 1, 0, cyna_copy_bool, cyna_drop_noop, cyna_eq_bool, cyna_hash_bool, NULL
};

const CynaTypeDesc cyna_desc_string = {
    sizeof(CynaString), sizeof(void *), 0, cyna_copy_string, cyna_drop_string, cyna_eq_string_desc, cyna_hash_string, NULL
};

static void cyna_reserve_bytes(unsigned char **data, int64_t *cap, int64_t want, int64_t elem_size) {
    if (*cap >= want) return;
    int64_t next = *cap == 0 ? 4 : *cap;
    while (next < want) next *= 2;
    *data = (unsigned char *)cyna_xrealloc_site(*data, (size_t)(next * elem_size), __FILE__, __LINE__, "runtime.dense.grow", __builtin_return_address(0));
    *cap = next;
}

CynaString cyna_rt_string_new_uninit(int64_t len) {
    if (len < 0) cyna_abort();
    CynaStringShared *shared = (CynaStringShared *)cyna_xmalloc_site(sizeof(CynaStringShared) + (size_t)len, __FILE__, __LINE__, "runtime.string", __builtin_return_address(0));
    cyna_string_shared_ref_init(shared);
    shared->len = len;
    return cyna_string_make_owned(shared->bytes, len);
}

void cyna_trace_message_abi(CynaString *out, CynaTraceContext *context, const CynaTraceHandle *handle) {
    *out = (CynaString){ .ptr = "", .len = 0 };
#if CYNA_TRACE_MESSAGE_BYTES > 0
    if (context == NULL || handle == NULL) return;
    CynaStringShared *shared = (CynaStringShared *)cyna_try_malloc_site(
        sizeof(CynaStringShared) + CYNA_TRACE_MESSAGE_BYTES,
        __FILE__, __LINE__, "runtime.trace.message", __builtin_return_address(0));
    if (shared == NULL) return;
    const size_t length = cyna_trace_copy_message_abi(context, handle,
        (unsigned char *)shared->bytes, CYNA_TRACE_MESSAGE_BYTES);
    if (length == 0) {
        cyna_xfree(shared);
        return;
    }
    cyna_string_shared_ref_init(shared);
    shared->len = (int64_t)length;
    *out = cyna_string_make_owned(shared->bytes, (int64_t)length);
#else
    (void)context;
    (void)handle;
#endif
}

int cyna_rt_utf8_valid(const unsigned char *ptr, size_t len) {
    size_t i = 0;
    while (i < len) {
        unsigned char b0 = ptr[i];
        if (b0 <= 0x7f) {
            i += 1;
            continue;
        }
        if ((b0 & 0xe0u) == 0xc0u) {
            if (i + 1 >= len) return 0;
            unsigned char b1 = ptr[i + 1];
            if ((b1 & 0xc0u) != 0x80u) return 0;
            if (b0 < 0xc2u) return 0;
            i += 2;
            continue;
        }
        if ((b0 & 0xf0u) == 0xe0u) {
            if (i + 2 >= len) return 0;
            unsigned char b1 = ptr[i + 1];
            unsigned char b2 = ptr[i + 2];
            if ((b1 & 0xc0u) != 0x80u || (b2 & 0xc0u) != 0x80u) return 0;
            if (b0 == 0xe0u && b1 < 0xa0u) return 0;
            if (b0 == 0xedu && b1 >= 0xa0u) return 0;
            i += 3;
            continue;
        }
        if ((b0 & 0xf8u) == 0xf0u) {
            if (i + 3 >= len) return 0;
            unsigned char b1 = ptr[i + 1];
            unsigned char b2 = ptr[i + 2];
            unsigned char b3 = ptr[i + 3];
            if ((b1 & 0xc0u) != 0x80u || (b2 & 0xc0u) != 0x80u || (b3 & 0xc0u) != 0x80u) return 0;
            if (b0 == 0xf0u && b1 < 0x90u) return 0;
            if (b0 > 0xf4u) return 0;
            if (b0 == 0xf4u && b1 >= 0x90u) return 0;
            i += 4;
            continue;
        }
        return 0;
    }
    return 1;
}

int cyna_rt_utf8_first_issue(const unsigned char *ptr, size_t len, size_t *offset) {
    size_t i = 0;
    while (i < len) {
        unsigned char first = ptr[i];
        if (first < 0x80u) { i++; continue; }
        *offset = i;
        if (first == 0xc0u || first == 0xc1u) return 3;
        if (first < 0xc2u || first > 0xf4u) return first > 0xf4u ? 5 : 0;
        size_t width = first < 0xe0u ? 2u : first < 0xf0u ? 3u : 4u;
        for (size_t j = 1; j < width && i + j < len; j++) {
            if ((ptr[i + j] & 0xc0u) != 0x80u) return 1;
        }
        if (len - i < width) return 2;
        unsigned char second = ptr[i + 1];
        if ((first == 0xe0u && second < 0xa0u) ||
            (first == 0xf0u && second < 0x90u)) return 3;
        if (first == 0xedu && second >= 0xa0u) return 4;
        if (first == 0xf4u && second >= 0x90u) return 5;
        i += width;
    }
    *offset = len;
    return -1;
}


static size_t cyna_valid_utf8_unit(const unsigned char *ptr, size_t remaining) {
    const unsigned char first = ptr[0];
    size_t width = first < 0x80u ? 1u : first < 0xe0u ? 2u : first < 0xf0u ? 3u : 4u;
    if (width > remaining) return 0;
    return cyna_rt_utf8_valid(ptr, width) ? width : 0;
}

CynaString cyna_rt_string_from_host_lossy(const char *ptr, int64_t len) {
    if (len < 0) cyna_abort();
    const unsigned char *bytes = (const unsigned char *)ptr;
    const size_t length = (size_t)len;
    size_t output_length = 0;
    for (size_t i = 0; i < length;) {
        size_t width = cyna_valid_utf8_unit(bytes + i, length - i);
        size_t increment = width == 0 ? 3u : width;
        if (output_length > (size_t)INT64_MAX - increment) cyna_abort();
        output_length += increment;
        i += width == 0 ? 1u : width;
    }
    CynaString out = cyna_rt_string_new_uninit((int64_t)output_length);
    size_t written = 0;
    for (size_t i = 0; i < length;) {
        size_t width = cyna_valid_utf8_unit(bytes + i, length - i);
        if (width == 0) {
            memcpy((char *)out.ptr + written, "\xef\xbf\xbd", 3);
            written += 3;
            i += 1;
        } else {
            memcpy((char *)out.ptr + written, bytes + i, width);
            written += width;
            i += width;
        }
    }
    return out;
}

CynaString cyna_string_from_bytes(CynaBytes bytes) {
    if (bytes.len < 0) cyna_abort();
    CynaString out = cyna_rt_string_new_uninit(bytes.len);
    if (bytes.len != 0) memcpy((char *)out.ptr, bytes.ptr, (size_t)bytes.len);
    return out;
}

typedef struct {
    uint8_t is_ok;
    CynaString ok;
    int32_t err;
    CynaTraceHandle trace;
} CynaResultStringUtf8Error;

void cyna_string_from_bytes_checked_into(CynaResultStringUtf8Error *out, const CynaBytes *bytes) {
    if (bytes->len < 0) cyna_abort();
    out->trace = (CynaTraceHandle){0};
    size_t offset = 0;
    int issue = cyna_rt_utf8_first_issue((const unsigned char *)bytes->ptr, (size_t)bytes->len, &offset);
    if (issue >= 0) {
        out->is_ok = 1;
        out->ok = (CynaString){ .ptr = NULL, .len = 0 };
        out->err = issue;
        return;
    }
    out->is_ok = 0;
    out->ok = cyna_string_from_bytes(*bytes);
    out->err = 0;
}

void cyna_string_from_bytes_into(CynaString *dst, const CynaBytes *bytes) {
    *dst = cyna_string_from_bytes(*bytes);
}

CynaDense *cyna_dense_from_owned_parts(const CynaTypeDesc *elem_desc, unsigned char *data, int64_t len, int64_t cap) {
    CynaDense *dense = (CynaDense *)cyna_rt_tracked_alloc_site(sizeof(CynaDense), __FILE__, __LINE__, "runtime.dense.owned");
    if (dense == NULL) return NULL;
    if (elem_desc == NULL) cyna_abort();
    if (len < 0 || cap < len) cyna_abort();
    if (cap == 0 && data != NULL) cyna_abort();
    if (cap != 0 && data == NULL) cyna_abort();
    dense->elem_desc = elem_desc;
    dense->len = len;
    dense->cap = cap;
    dense->data = data;
    return dense;
}

CynaString cyna_string_copy(CynaString value) {
    const int64_t len = cyna_string_logical_len(value);
    CynaString out = cyna_rt_string_new_uninit(len);
    if (len != 0) memcpy((char *)out.ptr, value.ptr, (size_t)len);
    return out;
}

void cyna_string_copy_into(CynaString *dst, const CynaString *value) {
    *dst = cyna_string_copy(*value);
}

CynaString cyna_string_share(CynaString value) {
    return cyna_copy_string_value(value);
}

void cyna_string_share_into(CynaString *dst, const CynaString *src) {
    *dst = cyna_copy_string_value(*src);
}

void cyna_string_release(CynaString value) {
    cyna_drop_string_value(value);
}

void cyna_string_release_at(const CynaString *value) {
    cyna_drop_string_value(*value);
}

static void cyna_fmt_copy(char *dst, const char *src, int64_t len) {
    for (int64_t i = 0; i < len; i += 1) {
        dst[i] = src[i];
    }
}

static int64_t cyna_fmt_scalar_count(const char *ptr, int64_t len) {
    int64_t count = 0;
    for (int64_t i = 0; i < len; i += 1) {
        if ((((unsigned char)ptr[i]) & 0xc0u) != 0x80u) count += 1;
    }
    return count;
}

static CynaString cyna_fmt_append_padded_bytes(CynaString acc, const char *ptr, int64_t len, int64_t width, int32_t alignment) {
    const int64_t acc_len = cyna_string_logical_len(acc);
    const int64_t content_width = cyna_fmt_scalar_count(ptr, len);
    int64_t padding = width > content_width ? width - content_width : 0;
    int64_t left_padding = 0;
    int64_t right_padding = padding;
    if (alignment == 1) {
        left_padding = padding;
        right_padding = 0;
    } else if (alignment == 2) {
        left_padding = padding / 2;
        right_padding = padding - left_padding;
    }
    CynaString out = cyna_rt_string_new_uninit(acc_len + left_padding + len + right_padding);
    cyna_fmt_copy((char *)out.ptr, acc.ptr, acc_len);
    for (int64_t i = 0; i < left_padding; i += 1) ((char *)out.ptr)[acc_len + i] = ' ';
    cyna_fmt_copy((char *)out.ptr + acc_len + left_padding, ptr, len);
    for (int64_t i = 0; i < right_padding; i += 1) ((char *)out.ptr)[acc_len + left_padding + len + i] = ' ';
    cyna_string_release(acc);
    return out;
}

static int64_t cyna_fmt_write_unsigned(char *buf, uint64_t value, uint32_t base, _Bool upper) {
    char tmp[65];
    int index = (int)sizeof(tmp);
    do {
        const uint64_t digit = value % (uint64_t)base;
        tmp[index - 1] = (char)(digit < 10u ? ('0' + digit) : ((upper ? 'A' : 'a') + (digit - 10u)));
        value /= (uint64_t)base;
        index -= 1;
    } while (value != 0);
    const int64_t len = (int64_t)(sizeof(tmp) - (size_t)index);
    cyna_fmt_copy(buf, tmp + index, len);
    return len;
}

static int64_t cyna_fmt_write_signed(char *buf, int64_t value) {
    uint64_t magnitude;
    if (value < 0) {
        buf[0] = '-';
        magnitude = (uint64_t)(-(value + 1)) + 1u;
        return 1 + cyna_fmt_write_unsigned(buf + 1, magnitude, 10u, 0);
    }
    magnitude = (uint64_t)value;
    return cyna_fmt_write_unsigned(buf, magnitude, 10u, 0);
}

CynaString cyna_rt_fmt_empty(void) {
    return cyna_rt_string_new_uninit(0);
}

CynaString cyna_rt_fmt_append_string(CynaString acc, CynaString value, int64_t width, int32_t alignment) {
    return cyna_fmt_append_padded_bytes(acc, value.ptr, cyna_string_logical_len(value), width, alignment);
}

CynaString cyna_rt_fmt_append_int(CynaString acc, int64_t value, int32_t is_signed, int32_t format, int64_t width, int32_t alignment) {
    char buf[66];
    int64_t len;
    if (format == 0 && is_signed) {
        len = cyna_fmt_write_signed(buf, value);
    } else {
        const uint32_t base = format == 1 ? 2u : (format == 2 ? 8u : (format == 3 || format == 4 ? 16u : 10u));
        len = cyna_fmt_write_unsigned(buf, (uint64_t)value, base, format == 4);
    }
    return cyna_fmt_append_padded_bytes(acc, buf, len, width, alignment);
}

#ifndef CYNA_FREESTANDING_NO_FLOAT
static int64_t cyna_fmt_write_float_freestanding(char *buf, double value, int64_t precision) {
    if (value != value) {
        cyna_fmt_copy(buf, "nan", 3);
        return 3;
    }
    int64_t cursor = 0;
    if (value < 0.0) {
        buf[cursor] = '-';
        cursor += 1;
        value = -value;
    }
    if (value > 1.0e18) {
        cyna_fmt_copy(buf + cursor, "inf", 3);
        return cursor + 3;
    }
    uint64_t scale = 1;
    for (int64_t i = 0; i < precision; i += 1) scale *= 10u;
    const uint64_t rounded = (uint64_t)(value * (double)scale + 0.5);
    const uint64_t whole = rounded / scale;
    const uint64_t fraction = rounded % scale;
    char reverse[32];
    int reverse_len = 0;
    uint64_t remaining = whole;
    reverse_len = 0;
    do {
        reverse[reverse_len] = (char)('0' + (remaining % 10u));
        reverse_len += 1;
        remaining /= 10u;
    } while (remaining != 0);
    while (reverse_len > 0) {
        reverse_len -= 1;
        buf[cursor] = reverse[reverse_len];
        cursor += 1;
    }
    if (precision > 0) {
        buf[cursor] = '.';
        cursor += 1;
        uint64_t divisor = scale / 10u;
        while (divisor != 0) {
            buf[cursor] = (char)('0' + ((fraction / divisor) % 10u));
            cursor += 1;
            divisor /= 10u;
        }
    }
    return cursor;
}

static int64_t cyna_fmt_write_float(char *buf, double value, int64_t precision) {
#ifdef CYNA_FREESTANDING
    return cyna_fmt_write_float_freestanding(buf, value, precision);
#else
    const int written = snprintf(buf, 512, "%.*f", (int)precision, value);
    if (written < 0) cyna_rt_abort();
    if (written >= 512) {
        cyna_fmt_copy(buf, "inf", 3);
        return 3;
    }
    for (int i = 0; i < written; i += 1) {
        if (buf[i] == ',') buf[i] = '.';
    }
    return (int64_t)written;
#endif
}

CynaString cyna_rt_fmt_append_float(CynaString acc, double value, int64_t precision, int64_t width, int32_t alignment) {
    char buf[512];
    const int64_t len = cyna_fmt_write_float(buf, value, precision);
    return cyna_fmt_append_padded_bytes(acc, buf, len, width, alignment);
}
#endif

void cyna_rt_fmt_empty_into(CynaString *dst) {
    *dst = cyna_rt_fmt_empty();
}

void cyna_rt_fmt_append_string_into(CynaString *dst, const CynaString *acc, const CynaString *value, int64_t width, int32_t alignment) {
    *dst = cyna_rt_fmt_append_string(*acc, *value, width, alignment);
}

void cyna_rt_fmt_append_int_into(CynaString *dst, const CynaString *acc, int64_t value, int32_t is_signed, int32_t format, int64_t width, int32_t alignment) {
    *dst = cyna_rt_fmt_append_int(*acc, value, is_signed, format, width, alignment);
}

#ifndef CYNA_FREESTANDING_NO_FLOAT
void cyna_rt_fmt_append_float_into(CynaString *dst, const CynaString *acc, double value, int64_t precision, int64_t width, int32_t alignment) {
    *dst = cyna_rt_fmt_append_float(*acc, value, precision, width, alignment);
}
#endif

static int64_t cyna_fmt_buffer_write_padded(
    char *dest,
    int64_t capacity,
    int64_t offset,
    const char *ptr,
    int64_t len,
    int64_t width,
    int32_t alignment
) {
    if (offset < 0) return -1;
    const int64_t content_width = cyna_fmt_scalar_count(ptr, len);
    const int64_t padding = width > content_width ? width - content_width : 0;
    int64_t left_padding = 0;
    int64_t right_padding = padding;
    if (alignment == 1) {
        left_padding = padding;
        right_padding = 0;
    } else if (alignment == 2) {
        left_padding = padding / 2;
        right_padding = padding - left_padding;
    }
    if (offset > capacity || left_padding > capacity - offset) return -1;
    const int64_t after_left = offset + left_padding;
    if (len > capacity - after_left) return -1;
    const int64_t after_value = after_left + len;
    if (right_padding > capacity - after_value) return -1;

    for (int64_t i = 0; i < left_padding; i += 1) dest[after_left - left_padding + i] = ' ';
    cyna_fmt_copy(dest + after_left, ptr, len);
    for (int64_t i = 0; i < right_padding; i += 1) dest[after_value + i] = ' ';
    return after_value + right_padding;
}

int64_t cyna_rt_fmt_buffer_string(
    char *dest,
    int64_t capacity,
    int64_t offset,
    const char *ptr,
    int64_t len,
    int64_t width,
    int32_t alignment
) {
    return cyna_fmt_buffer_write_padded(dest, capacity, offset, ptr, len, width, alignment);
}

int64_t cyna_rt_fmt_buffer_int(
    char *dest,
    int64_t capacity,
    int64_t offset,
    int64_t value,
    int32_t is_signed,
    int32_t format,
    int64_t width,
    int32_t alignment
) {
    char buf[66];
    int64_t len;
    if (format == 0 && is_signed) {
        len = cyna_fmt_write_signed(buf, value);
    } else {
        const uint32_t base = format == 1 ? 2u : (format == 2 ? 8u : (format == 3 || format == 4 ? 16u : 10u));
        len = cyna_fmt_write_unsigned(buf, (uint64_t)value, base, format == 4);
    }
    return cyna_fmt_buffer_write_padded(dest, capacity, offset, buf, len, width, alignment);
}

#ifndef CYNA_FREESTANDING_NO_FLOAT
int64_t cyna_rt_fmt_buffer_float(
    char *dest,
    int64_t capacity,
    int64_t offset,
    double value,
    int64_t precision,
    int64_t width,
    int32_t alignment
) {
    char buf[512];
    const int64_t len = cyna_fmt_write_float(buf, value, precision);
    return cyna_fmt_buffer_write_padded(dest, capacity, offset, buf, len, width, alignment);
}
#endif

uint8_t cyna_string_eq(const char *lhs_ptr, int64_t lhs_len, const char *rhs_ptr, int64_t rhs_len) {
    lhs_len = (int64_t)(((uint64_t)lhs_len) & ~cyna_string_owned_bit_u64());
    rhs_len = (int64_t)(((uint64_t)rhs_len) & ~cyna_string_owned_bit_u64());
    if (lhs_len != rhs_len) return 0;
    if (lhs_len == 0) return 1;
    return memcmp(lhs_ptr, rhs_ptr, (size_t)lhs_len) == 0 ? 1 : 0;
}

uint8_t cyna_rt_sequence_eq(const void *lhs_ptr, int64_t lhs_len, const void *rhs_ptr, int64_t rhs_len, const CynaTypeDesc *elem_desc) {
    if (lhs_len != rhs_len) return 0;
    if (lhs_len < 0) cyna_abort();
    if (lhs_len == 0) return 1;
    if (lhs_ptr == NULL || rhs_ptr == NULL || elem_desc == NULL || elem_desc->eq == NULL) cyna_abort();
    const unsigned char *lhs = (const unsigned char *)lhs_ptr;
    const unsigned char *rhs = (const unsigned char *)rhs_ptr;
    for (int64_t i = 0; i < lhs_len; i += 1) {
        const void *lhs_elem = lhs + (i * elem_desc->size);
        const void *rhs_elem = rhs + (i * elem_desc->size);
        if (!elem_desc->eq(lhs_elem, rhs_elem, elem_desc)) return 0;
    }
    return 1;
}

uint8_t cyna_rt_sparse_eq(const void *lhs_data, const unsigned char *lhs_occupied, int64_t lhs_len, int64_t lhs_cap, const void *rhs_data, const unsigned char *rhs_occupied, int64_t rhs_len, int64_t rhs_cap, const CynaTypeDesc *elem_desc) {
    if (lhs_len != rhs_len) return 0;
    if (lhs_len < 0 || lhs_cap < lhs_len) cyna_abort();
    if (rhs_len < 0 || rhs_cap < rhs_len) cyna_abort();
    const int64_t max_cap = lhs_cap > rhs_cap ? lhs_cap : rhs_cap;
    if (max_cap == 0) return 1;
    if (elem_desc == NULL || elem_desc->eq == NULL) cyna_abort();
    if ((lhs_cap != 0 && (lhs_data == NULL || lhs_occupied == NULL)) || (rhs_cap != 0 && (rhs_data == NULL || rhs_occupied == NULL))) cyna_abort();
    const unsigned char *lhs = (const unsigned char *)lhs_data;
    const unsigned char *rhs = (const unsigned char *)rhs_data;
    for (int64_t i = 0; i < max_cap; i += 1) {
        const uint8_t lhs_present = (i < lhs_cap && lhs_occupied[i] != 0);
        const uint8_t rhs_present = (i < rhs_cap && rhs_occupied[i] != 0);
        if (lhs_present != rhs_present) return 0;
        if (!lhs_present) continue;
        const void *lhs_elem = lhs + (i * elem_desc->size);
        const void *rhs_elem = rhs + (i * elem_desc->size);
        if (!elem_desc->eq(lhs_elem, rhs_elem, elem_desc)) return 0;
    }
    return 1;
}

uint8_t cyna_string_starts_with(const char *string_ptr, int64_t string_len, const char *prefix_ptr, int64_t prefix_len) {
    string_len = (int64_t)(((uint64_t)string_len) & ~cyna_string_owned_bit_u64());
    prefix_len = (int64_t)(((uint64_t)prefix_len) & ~cyna_string_owned_bit_u64());
    if (prefix_len > string_len) return 0;
    if (prefix_len == 0) return 1;
    return memcmp(string_ptr, prefix_ptr, (size_t)prefix_len) == 0 ? 1 : 0;
}

uint8_t cyna_string_ends_with(const char *string_ptr, int64_t string_len, const char *suffix_ptr, int64_t suffix_len) {
    string_len = (int64_t)(((uint64_t)string_len) & ~cyna_string_owned_bit_u64());
    suffix_len = (int64_t)(((uint64_t)suffix_len) & ~cyna_string_owned_bit_u64());
    if (suffix_len > string_len) return 0;
    if (suffix_len == 0) return 1;
    return memcmp(string_ptr + (string_len - suffix_len), suffix_ptr, (size_t)suffix_len) == 0 ? 1 : 0;
}

uint8_t cyna_string_contains(const char *string_ptr, int64_t string_len, const char *needle_ptr, int64_t needle_len) {
    string_len = (int64_t)(((uint64_t)string_len) & ~cyna_string_owned_bit_u64());
    needle_len = (int64_t)(((uint64_t)needle_len) & ~cyna_string_owned_bit_u64());
    int64_t i;
    if (needle_len == 0) return 1;
    if (needle_len > string_len) return 0;
    for (i = 0; i <= string_len - needle_len; i += 1) {
        if (memcmp(string_ptr + i, needle_ptr, (size_t)needle_len) == 0) return 1;
    }
    return 0;
}

CynaOptionalI64 cyna_string_find(const char *string_ptr, int64_t string_len, const char *needle_ptr, int64_t needle_len) {
    string_len = (int64_t)(((uint64_t)string_len) & ~cyna_string_owned_bit_u64());
    needle_len = (int64_t)(((uint64_t)needle_len) & ~cyna_string_owned_bit_u64());
    int64_t i;
    if (needle_len == 0) return (CynaOptionalI64){ 1, 0 };
    if (needle_len > string_len) return (CynaOptionalI64){ 0, 0 };
    for (i = 0; i <= string_len - needle_len; i += 1) {
        if (memcmp(string_ptr + i, needle_ptr, (size_t)needle_len) == 0) {
            return (CynaOptionalI64){ 1, i };
        }
    }
    return (CynaOptionalI64){ 0, 0 };
}

CynaOptionalI64 cyna_string_rfind(const char *string_ptr, int64_t string_len, const char *needle_ptr, int64_t needle_len) {
    string_len = (int64_t)(((uint64_t)string_len) & ~cyna_string_owned_bit_u64());
    needle_len = (int64_t)(((uint64_t)needle_len) & ~cyna_string_owned_bit_u64());
    int64_t i;
    if (needle_len == 0) return (CynaOptionalI64){ 1, string_len };
    if (needle_len > string_len) return (CynaOptionalI64){ 0, 0 };
    for (i = string_len - needle_len; i >= 0; i -= 1) {
        if (memcmp(string_ptr + i, needle_ptr, (size_t)needle_len) == 0) {
            return (CynaOptionalI64){ 1, i };
        }
        if (i == 0) break;
    }
    return (CynaOptionalI64){ 0, 0 };
}

CynaString cyna_string_slice(CynaString value, int64_t start, int64_t end) {
    int64_t len = cyna_string_logical_len(value);
    if (start < 0 || end < start || end > len) cyna_abort();
    /* A slice of a valid UTF-8 string must begin and end at character boundaries. */
    if ((start < len && ((unsigned char)value.ptr[start] & 0xc0) == 0x80) ||
        (end < len && ((unsigned char)value.ptr[end] & 0xc0) == 0x80)) cyna_abort();
    CynaString out = cyna_rt_string_new_uninit(end - start);
    if (end != start) memcpy((char *)out.ptr, value.ptr + start, (size_t)(end - start));
    return out;
}

void cyna_string_slice_into(CynaString *dst, const CynaString *value, int64_t start, int64_t end) {
    *dst = cyna_string_slice(*value, start, end);
}

typedef struct {
    uint8_t is_ok;
    CynaString ok;
    int32_t err;
    CynaTraceHandle trace;
} CynaResultStringSliceError;

void cyna_string_try_slice_checked_into(void *raw_out, const CynaString *value, int64_t start, int64_t end) {
    CynaResultStringSliceError *out = (CynaResultStringSliceError *)raw_out;
    int64_t len = cyna_string_logical_len(*value);
    out->trace = (CynaTraceHandle){0};
    if (start < 0 || end < start || end > len ||
        (start < len && ((unsigned char)value->ptr[start] & 0xc0) == 0x80) ||
        (end < len && ((unsigned char)value->ptr[end] & 0xc0) == 0x80)) {
        out->is_ok = 1;
        out->ok = (CynaString){ .ptr = NULL, .len = 0 };
        out->err = 0;
        return;
    }
    out->is_ok = 0;
    out->ok = cyna_string_slice(*value, start, end);
    out->err = 0;
}

void cyna_string_find_into(CynaOptionalI64 *dst, const char *string_ptr, int64_t string_len, const char *needle_ptr, int64_t needle_len) {
    *dst = cyna_string_find(string_ptr, string_len, needle_ptr, needle_len);
}

void cyna_string_rfind_into(CynaOptionalI64 *dst, const char *string_ptr, int64_t string_len, const char *needle_ptr, int64_t needle_len) {
    *dst = cyna_string_rfind(string_ptr, string_len, needle_ptr, needle_len);
}

static CynaDense *cyna_dense_core_new(const CynaTypeDesc *elem) {
    CynaDense *dense = (CynaDense *)cyna_xmalloc_site(sizeof(CynaDense), __FILE__, __LINE__, "runtime.dense", __builtin_return_address(0));
    dense->elem_desc = elem;
    dense->len = 0;
    dense->cap = 0;
    dense->data = NULL;
    return dense;
}

static CynaDense *cyna_dense_core_copy(void *list_ptr, const CynaTypeDesc *elem) {
    CynaDense *src = (CynaDense *)list_ptr;
    int64_t elem_size = elem->size;
    if (src->elem_desc != elem) cyna_abort();
    CynaDense *dst = cyna_dense_core_new(elem);
    if (src->cap != 0) {
        dst->data = (unsigned char *)cyna_xmalloc_site((size_t)(src->cap * elem_size), __FILE__, __LINE__, "runtime.dense.copy.data", __builtin_return_address(0));
        dst->cap = src->cap;
    }
    if (src->len != 0) {
        for (int64_t i = 0; i < src->len; i += 1) {
            elem->copy(dst->data + ((size_t)i * (size_t)elem_size), src->data + ((size_t)i * (size_t)elem_size), elem);
        }
        dst->len = src->len;
    }
    return dst;
}

static void cyna_dense_core_drop(void *list_ptr, const CynaTypeDesc *elem) {
    CynaDense *dense = (CynaDense *)list_ptr;
    for (int64_t i = 0; i < dense->len; i += 1) {
        elem->drop(dense->data + ((size_t)i * (size_t)elem->size), elem);
    }
    cyna_xfree(dense->data);
    cyna_xfree(dense);
}
