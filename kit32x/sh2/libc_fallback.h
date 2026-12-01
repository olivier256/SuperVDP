#ifndef LIBC_FALLBACK_H
#define LIBC_FALLBACK_H

#include <stddef.h>

/* The freestanding SH2 build has no C library to provide these functions. */
void *memcpy(void *dst, const void *src, size_t n);
void *memset(void *dst, int c, size_t n);

#endif
