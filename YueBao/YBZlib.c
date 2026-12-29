#include "YBZlib.h"
#include <zlib.h>
#include <string.h>

int yb_inflate(const unsigned char *src, size_t srcLen, unsigned char *dst, size_t *dstLen) {
    z_stream strm;
    memset(&strm, 0, sizeof(strm));
    if (inflateInit2(&strm, -MAX_WBITS) != Z_OK) { return -1; }
    strm.next_in = (Bytef *)src;
    strm.avail_in = (uInt)srcLen;
    strm.next_out = (Bytef *)dst;
    strm.avail_out = (uInt)(*dstLen);
    int r = inflate(&strm, Z_FINISH);
    *dstLen = (size_t)strm.total_out;
    inflateEnd(&strm);
    return (r == Z_STREAM_END) ? 0 : -2;
}

unsigned int yb_crc32(unsigned int crc, const unsigned char *buf, size_t len) {
    return (unsigned int)crc32((uLong)crc, (const Bytef *)buf, (uInt)len);
}
