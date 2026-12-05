#include <stddef.h>
__attribute__((noinline)) size_t bench_apply(size_t value, size_t (*callback)(size_t)) {
    return callback(value);
}
