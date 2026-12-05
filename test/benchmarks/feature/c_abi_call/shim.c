#include <stddef.h>
static volatile size_t calls = 0;
__attribute__((noinline)) size_t bench_step(size_t delta) {
    calls += delta;
    return calls;
}
