#import "StickerOpusEncoder.h"
#import <opus/opus.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void writeLE(uint8_t *p, uint64_t value, int bytes) {
    for (int i = 0; i < bytes; i++) p[i] = (uint8_t)(value >> (8 * i));
}

static BOOL writePage(FILE *file, uint32_t serial, uint32_t sequence, uint8_t flags,
                      uint64_t granule, const uint8_t *packet, size_t length) {
    size_t segments = length / 255 + 1;
    if (segments > 255) return NO;
    size_t size = 27 + segments + length;
    uint8_t *page = calloc(1, size);
    if (!page) return NO;
    memcpy(page, "OggS", 4);
    page[5] = flags;
    writeLE(page + 6, granule, 8);
    writeLE(page + 14, serial, 4);
    writeLE(page + 18, sequence, 4);
    page[26] = (uint8_t)segments;
    for (size_t i = 0; i < segments; i++) page[27 + i] = (uint8_t)(i + 1 == segments ? length % 255 : 255);
    memcpy(page + 27 + segments, packet, length);
    uint32_t crc = 0;
    for (size_t i = 0; i < size; i++) {
        crc ^= (uint32_t)page[i] << 24;
        for (int bit = 0; bit < 8; bit++) crc = (crc & 0x80000000U) ? (crc << 1) ^ 0x04c11db7U : crc << 1;
    }
    writeLE(page + 22, crc, 4);
    BOOL success = fwrite(page, 1, size, file) == size;
    free(page);
    return success;
}

BOOL StickerEncodeOggOpus(const int16_t *samples, NSUInteger count, NSString *path) {
    if (!samples || count == 0 || count > 480000) return NO;
    int error = 0;
    OpusEncoder *encoder = opus_encoder_create(48000, 1, OPUS_APPLICATION_AUDIO, &error);
    if (!encoder || error != OPUS_OK) return NO;
    opus_int32 lookahead = 0;
    if (opus_encoder_ctl(encoder, OPUS_SET_BITRATE(48000)) != OPUS_OK ||
        opus_encoder_ctl(encoder, OPUS_GET_LOOKAHEAD(&lookahead)) != OPUS_OK || lookahead < 0 || lookahead > UINT16_MAX) {
        opus_encoder_destroy(encoder);
        return NO;
    }
    FILE *file = fopen(path.fileSystemRepresentation, "wb");
    if (!file) { opus_encoder_destroy(encoder); return NO; }
    uint8_t head[19] = {'O','p','u','s','H','e','a','d',1,1};
    writeLE(head + 10, (uint16_t)lookahead, 2);
    writeLE(head + 12, 48000, 4);
    const uint8_t tags[] = {'O','p','u','s','T','a','g','s', 0,0,0,0, 0,0,0,0};
    uint32_t serial = arc4random();
    BOOL ok = writePage(file, serial, 0, 2, 0, head, sizeof(head)) &&
              writePage(file, serial, 1, 0, 0, tags, sizeof(tags));
    const NSUInteger frameSize = 960;
    NSUInteger frameCount = (count + (NSUInteger)lookahead + frameSize - 1) / frameSize;
    for (NSUInteger index = 0; ok && index < frameCount; index++) {
        int16_t frame[960] = {0};
        NSUInteger start = index * frameSize;
        NSUInteger copied = start < count ? MIN(frameSize, count - start) : 0;
        if (copied) memcpy(frame, samples + start, copied * sizeof(int16_t));
        uint8_t packet[1275];
        int length = opus_encode(encoder, frame, (int)frameSize, packet, sizeof(packet));
        BOOL last = index + 1 == frameCount;
        uint64_t granule = last ? (uint64_t)lookahead + count : (index + 1) * frameSize;
        ok = length > 0 && writePage(file, serial, (uint32_t)index + 2, last ? 4 : 0, granule, packet, (size_t)length);
    }
    if (fclose(file) != 0) ok = NO;
    opus_encoder_destroy(encoder);
    return ok;
}
