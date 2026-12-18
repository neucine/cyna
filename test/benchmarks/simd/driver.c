#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifdef __APPLE__
#include <mach/mach_time.h>
#endif

extern void bench_scalar_scale(float* data, int64_t length);
extern void bench_simd_scale(float* data, int64_t length);
extern void bench_scalar_poly(float* data, int64_t length);
extern void bench_simd_poly(float* data, int64_t length);
extern void bench_scalar_wrap(uint32_t* data, int64_t length);
extern void bench_simd_wrap(uint32_t* data, int64_t length);

typedef void (*kernel_fn)(void*, size_t);
typedef void (*transform_fn)(void*, size_t);

typedef struct {
    const char* name;
    kernel_fn function;
} variant;

typedef struct {
    const char* name;
    const variant* variants;
    size_t variant_count;
    transform_fn fill;
    transform_fn reference;
    uint64_t samples[3][16];
} kernel;

static const float scale_factor = 0.99999f;
static uint64_t random_state = UINT64_C(0x9e3779b97f4a7c15);

static void call_scalar_scale(void* data, size_t length) {
    bench_scalar_scale((float*)data, (int64_t)length);
}

static void call_simd_scale(void* data, size_t length) {
    bench_simd_scale((float*)data, (int64_t)length);
}

static void call_scalar_poly(void* data, size_t length) {
    bench_scalar_poly((float*)data, (int64_t)length);
}

static void call_simd_poly(void* data, size_t length) {
    bench_simd_poly((float*)data, (int64_t)length);
}

static void call_scalar_wrap(void* data, size_t length) {
    bench_scalar_wrap((uint32_t*)data, (int64_t)length);
}

static void call_simd_wrap(void* data, size_t length) {
    bench_simd_wrap((uint32_t*)data, (int64_t)length);
}

static uint32_t next_random(void) {
    random_state ^= random_state << 13;
    random_state ^= random_state >> 7;
    random_state ^= random_state << 17;
    return (uint32_t)random_state;
}

static void fill_float(void* data, size_t length) {
    float* values = data;
    for (size_t index = 0; index < length; index++) {
        values[index] = ((float)(next_random() & 0xffffffu) / 8388608.0f) - 1.0f;
    }
}

static void fill_word(void* data, size_t length) {
    uint32_t* values = data;
    for (size_t index = 0; index < length; index++) {
        values[index] = next_random();
    }
}

static void reference_scale(void* data, size_t length) {
    float* values = data;
    for (size_t index = 0; index < length; index++) {
        values[index] = values[index] * scale_factor;
    }
}

static void reference_poly(void* data, size_t length) {
    float* values = data;
    const float coefficient = 0.125f;
    const float quarter = 0.25f;
    const float half = 0.5f;
    for (size_t index = 0; index < length; index++) {
        const float value = values[index];
        values[index] = ((coefficient * value - quarter) * value + half) * value + coefficient;
    }
}

static void reference_wrap(void* data, size_t length) {
    uint32_t* values = data;
    for (size_t index = 0; index < length; index++) {
        values[index] = values[index] * UINT32_C(1664525) + UINT32_C(1013904223);
    }
}

static uint64_t now_ns(void) {
#ifdef __APPLE__
    static mach_timebase_info_data_t timebase;
    if (timebase.denom == 0 && mach_timebase_info(&timebase) != KERN_SUCCESS) {
        fputs("mach_timebase_info failed\n", stderr);
        exit(1);
    }
    return (uint64_t)(((__uint128_t)mach_absolute_time() * timebase.numer) / timebase.denom);
#else
    struct timespec time;
    if (clock_gettime(CLOCK_MONOTONIC, &time) != 0) {
        perror("clock_gettime");
        exit(1);
    }
    return (uint64_t)time.tv_sec * UINT64_C(1000000000) + (uint64_t)time.tv_nsec;
#endif
}

static uint32_t word_at(const void* data, size_t index) {
    uint32_t word;
    memcpy(&word, (const char*)data + index * sizeof(uint32_t), sizeof(word));
    return word;
}

static int compare_bits(const char* label, const void* actual, const void* expected,
                        size_t length) {
    for (size_t index = 0; index < length; index++) {
        const uint32_t actual_bits = word_at(actual, index);
        const uint32_t expected_bits = word_at(expected, index);
        if (actual_bits != expected_bits) {
            fprintf(stderr, "%s mismatch at %zu: 0x%08" PRIx32 " versus 0x%08" PRIx32 "\n",
                    label, index, actual_bits, expected_bits);
            return 1;
        }
    }
    return 0;
}

static int check_guards(const char* label, const void* allocation, size_t guard_count,
                        size_t length, uint32_t sentinel) {
    for (size_t index = 0; index < guard_count; index++) {
        if (word_at(allocation, index) != sentinel) {
            fprintf(stderr, "%s overwrote the leading guard at %zu\n", label, index);
            return 1;
        }
        if (word_at(allocation, guard_count + length + index) != sentinel) {
            fprintf(stderr, "%s overwrote the trailing guard at %zu\n", label, index);
            return 1;
        }
    }
    return 0;
}

static int run_correctness(const kernel* kernels, size_t kernel_count) {
    static const size_t lengths[] = {0, 1, 3, 4, 5, 7, 8, 33, 1027};
    const size_t guard_count = 16;
    const uint32_t sentinel = 0x7fc01234u;

    for (size_t length_index = 0; length_index < sizeof(lengths) / sizeof(lengths[0]);
         length_index++) {
        const size_t length = lengths[length_index];
        const size_t total = length + guard_count * 2;
        void* allocation = NULL;
        void* input = NULL;
        void* expected = NULL;
        if (posix_memalign(&allocation, 64, total * sizeof(uint32_t)) != 0) {
            fputs("allocation failed\n", stderr);
            return 1;
        }
        input = (char*)allocation + guard_count * sizeof(uint32_t);
        expected = malloc((length == 0 ? 1 : length) * sizeof(uint32_t));
        if (expected == NULL) {
            fputs("allocation failed\n", stderr);
            free(allocation);
            return 1;
        }

        for (size_t kernel_index = 0; kernel_index < kernel_count; kernel_index++) {
            const kernel* current = &kernels[kernel_index];
            for (size_t variant_index = 0; variant_index < current->variant_count;
                 variant_index++) {
                const variant* selected = &current->variants[variant_index];
                for (size_t index = 0; index < total; index++) {
                    memcpy((char*)allocation + index * sizeof(uint32_t), &sentinel,
                           sizeof(sentinel));
                }
                random_state = UINT64_C(0x9e3779b97f4a7c15) ^
                               (uint64_t)(length + kernel_index * 31);
                current->fill(input, length);
                memcpy(expected, input, length * sizeof(uint32_t));
                current->reference(expected, length);
                selected->function(input, length);

                char label[128];
                snprintf(label, sizeof(label), "%s/%s at length %zu", current->name,
                         selected->name, length);
                if (compare_bits(label, input, expected, length) != 0) {
                    free(expected);
                    free(allocation);
                    return 1;
                }
                if (check_guards(label, allocation, guard_count, length, sentinel) != 0) {
                    free(expected);
                    free(allocation);
                    return 1;
                }
            }
        }
        free(expected);
        free(allocation);
    }
    return 0;
}

static void measure_kernel(kernel* current, size_t length, size_t repeats, size_t rounds,
                           size_t warmups) {
    void** buffers = calloc(current->variant_count, sizeof(void*));
    void* initial = malloc(length * sizeof(uint32_t));
    if (buffers == NULL || initial == NULL) {
        fputs("allocation failed\n", stderr);
        exit(1);
    }
    random_state = UINT64_C(0x9e3779b97f4a7c15);
    current->fill(initial, length);

    for (size_t variant_index = 0; variant_index < current->variant_count; variant_index++) {
        if (posix_memalign(&buffers[variant_index], 64, length * sizeof(uint32_t)) != 0) {
            fputs("allocation failed\n", stderr);
            exit(1);
        }
        memcpy(buffers[variant_index], initial, length * sizeof(uint32_t));
    }
    free(initial);

    for (size_t warmup = 0; warmup < warmups; warmup++) {
        for (size_t variant_index = 0; variant_index < current->variant_count; variant_index++) {
            for (size_t repeat = 0; repeat < repeats; repeat++) {
                current->variants[variant_index].function(buffers[variant_index], length);
            }
        }
    }

    for (size_t round = 0; round < rounds; round++) {
        for (size_t offset = 0; offset < current->variant_count; offset++) {
            const size_t variant_index = (round + offset) % current->variant_count;
            const uint64_t start = now_ns();
            for (size_t repeat = 0; repeat < repeats; repeat++) {
                current->variants[variant_index].function(buffers[variant_index], length);
            }
            current->samples[variant_index][round] = now_ns() - start;
        }
    }

    volatile uint32_t sink = 0;
    for (size_t variant_index = 0; variant_index < current->variant_count; variant_index++) {
        sink ^= word_at(buffers[variant_index], length / 2);
        free(buffers[variant_index]);
    }
    (void)sink;
    free(buffers);
}

static int compare_u64(const void* left, const void* right) {
    const uint64_t left_value = *(const uint64_t*)left;
    const uint64_t right_value = *(const uint64_t*)right;
    return (left_value > right_value) - (left_value < right_value);
}

int main(int argc, char** argv) {
    size_t length = 1048573;
    size_t repeats = 32;
    size_t rounds = 9;
    size_t warmups = 3;

    for (int index = 1; index < argc; index++) {
        if (strcmp(argv[index], "--length") == 0 && index + 1 < argc) {
            length = (size_t)strtoull(argv[++index], NULL, 10);
            continue;
        }
        if (strcmp(argv[index], "--repeats") == 0 && index + 1 < argc) {
            repeats = (size_t)strtoull(argv[++index], NULL, 10);
            continue;
        }
        if (strcmp(argv[index], "--rounds") == 0 && index + 1 < argc) {
            rounds = (size_t)strtoull(argv[++index], NULL, 10);
            continue;
        }
        if (strcmp(argv[index], "--warmups") == 0 && index + 1 < argc) {
            warmups = (size_t)strtoull(argv[++index], NULL, 10);
            continue;
        }
        fprintf(stderr, "usage: %s [--length N] [--repeats N] [--rounds N] [--warmups N]\n",
                argv[0]);
        return 2;
    }
    if (length == 0 || repeats == 0 || rounds == 0 || rounds > 16) {
        fputs("length, repeats, and rounds must be positive; rounds must be at most 16\n", stderr);
        return 2;
    }

    static const variant scale_variants[] = {
        {"scalar_novec", call_scalar_scale},
        {"scalar_auto", call_scalar_scale},
        {"vector", call_simd_scale},
    };
    static const variant poly_variants[] = {
        {"scalar_novec", call_scalar_poly},
        {"scalar_auto", call_scalar_poly},
        {"vector", call_simd_poly},
    };
    static const variant wrap_variants[] = {
        {"scalar_novec", call_scalar_wrap},
        {"scalar_auto", call_scalar_wrap},
        {"vector", call_simd_wrap},
    };
    kernel kernels[] = {
        {"scale", scale_variants, sizeof(scale_variants) / sizeof(scale_variants[0]), fill_float,
         reference_scale, {{0}}},
        {"poly", poly_variants, sizeof(poly_variants) / sizeof(poly_variants[0]), fill_float,
         reference_poly, {{0}}},
        {"wrap", wrap_variants, sizeof(wrap_variants) / sizeof(wrap_variants[0]), fill_word,
         reference_wrap, {{0}}},
    };
    const size_t kernel_count = sizeof(kernels) / sizeof(kernels[0]);

    if (run_correctness(kernels, kernel_count) != 0) {
        return 1;
    }
    for (size_t kernel_index = 0; kernel_index < kernel_count; kernel_index++) {
        measure_kernel(&kernels[kernel_index], length, repeats, rounds, warmups);
    }

    printf("{\"length\":%zu,\"repeats\":%zu,\"rounds\":%zu,\"warmups\":%zu,"
           "\"correctness\":\"passed\",\"kernels\":{",
           length, repeats, rounds, warmups);
    for (size_t kernel_index = 0; kernel_index < kernel_count; kernel_index++) {
        if (kernel_index != 0) {
            putchar(',');
        }
        printf("\"%s\":{", kernels[kernel_index].name);
        for (size_t variant_index = 0; variant_index < kernels[kernel_index].variant_count;
             variant_index++) {
            static const char* const variant_names[] = {"scalar_novec", "scalar_auto", "vector"};
            uint64_t sorted[16];
            memcpy(sorted, kernels[kernel_index].samples[variant_index],
                   rounds * sizeof(uint64_t));
            qsort(sorted, rounds, sizeof(uint64_t), compare_u64);
            const uint64_t median = sorted[rounds / 2];
            const double ns_per_element =
                (double)median / ((double)repeats * (double)length);
            if (variant_index != 0) {
                putchar(',');
            }
            printf("\"%s\":{\"samples_ns\":[", variant_names[variant_index]);
            for (size_t round = 0; round < rounds; round++) {
                if (round != 0) {
                    putchar(',');
                }
                printf("%" PRIu64, kernels[kernel_index].samples[variant_index][round]);
            }
            printf("],\"median_ns\":%" PRIu64 ",\"min_ns\":%" PRIu64
                   ",\"ns_per_element\":%.6f}",
                   median, sorted[0], ns_per_element);
        }
        putchar('}');
    }
    fputs("}}\n", stdout);
    return 0;
}
