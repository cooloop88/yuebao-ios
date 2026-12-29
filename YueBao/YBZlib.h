#ifndef YBZLIB_H
#define YBZLIB_H

#include <stddef.h>

/* Inflate a raw DEFLATE stream (as stored inside ZIP entries). Returns 0 on success. */
int yb_inflate(const unsigned char *src, size_t srcLen, unsigned char *dst, size_t *dstLen);

/* CRC32 (zlib compatible). */
unsigned int yb_crc32(unsigned int crc, const unsigned char *buf, size_t len);

#endif
