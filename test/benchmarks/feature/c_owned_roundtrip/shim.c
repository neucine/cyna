#include <stddef.h>
#include <stdlib.h>
static size_t outstanding = 0;
__attribute__((noinline)) void *bench_make(size_t value) {
    size_t *item = malloc(sizeof(size_t));
    if (item != NULL) { *item = value; outstanding += 1; }
    return item;
}
__attribute__((noinline)) size_t bench_take(void *raw) {
    size_t *item = raw;
    size_t value = *item;
    free(item);
    outstanding -= 1;
    return value;
}
size_t bench_outstanding(void) { return outstanding; }
