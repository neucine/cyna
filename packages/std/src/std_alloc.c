#include "../../../src/runtime/cyna.h"

void cyna_rt_install_root_allocator(CynaAllocator allocator);
void cyna_rt_init_bump_root_allocator(void *start, size_t size);
void cyna_rt_clear_root_allocator(void);
uint8_t cyna_rt_has_root_allocator(void);

void cyna_std_alloc_install_root_allocator(CynaAllocator allocator) {
    cyna_rt_install_root_allocator(allocator);
}

void cyna_std_alloc_init_bump_root(CynaBytes heap) {
    cyna_rt_init_bump_root_allocator(heap.ptr, (size_t)heap.len);
}

void cyna_std_alloc_clear_root(void) {
    cyna_rt_clear_root_allocator();
}

_Bool cyna_std_alloc_has_root(void) {
    return cyna_rt_has_root_allocator() ? 1 : 0;
}
