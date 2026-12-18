#import "StickerPNGQuantizer.h"
#import "exoquant.h"
#import <zlib.h>

static void AppendUInt32(NSMutableData *data, uint32_t value) {
    uint8_t bytes[] = { value >> 24, value >> 16, value >> 8, value };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void AppendChunk(NSMutableData *png, const char *type, const void *bytes, uint32_t length) {
    AppendUInt32(png, length);
    [png appendBytes:type length:4];
    if (length) [png appendBytes:bytes length:length];
    uLong checksum = crc32(0, (const Bytef *)type, 4);
    if (length) checksum = crc32(checksum, bytes, length);
    AppendUInt32(png, (uint32_t)checksum);
}

@implementation StickerPNGQuantizer

+ (NSData *)pngForImage:(UIImage *)image maximumBytes:(NSUInteger)maximumBytes {
    CGImageRef source = image.CGImage;
    if (!source) return nil;
    size_t width = CGImageGetWidth(source), height = CGImageGetHeight(source);
    // Only process the already-rendered sticker or tray canvases.
    if (width != height || (width != 512 && width != 96)) return nil;

    NSMutableData *rgba = [NSMutableData dataWithLength:width * height * 4];
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    if (!colorSpace) return nil;
    CGContextRef context = CGBitmapContextCreate(rgba.mutableBytes, width, height, 8, width * 4,
                                                  colorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (!context) return nil;
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), source);
    CGContextRelease(context);

    // ExoQuant expects straight RGBA; Core Graphics supplies premultiplied RGB.
    uint8_t *pixels = rgba.mutableBytes;
    for (size_t i = 0; i < width * height; i++) {
        uint8_t *p = pixels + i * 4;
        unsigned alpha = p[3];
        if (alpha == 0) p[0] = p[1] = p[2] = 0;
        else if (alpha < 255) {
            for (int c = 0; c < 3; c++) p[c] = (uint8_t)MIN(255u, (p[c] * 255u + alpha / 2) / alpha);
        }
    }

    // Upstream uses a global sort direction; serialize calls to the quantizer.
    @synchronized (self) {
        const int counts[] = { 256, 128, 64, 32, 16, 8, 4 };
        for (size_t attempt = 0; attempt < sizeof(counts) / sizeof(counts[0]); attempt++) {
            int colors = counts[attempt];
            exq_data *quantizer = exq_init();
            if (!quantizer) return nil;
            exq_feed(quantizer, pixels, (int)(width * height));
            exq_quantize(quantizer, colors);
            uint8_t palette[256 * 4] = {0};
            exq_get_palette(quantizer, palette, colors);
            NSMutableData *indices = [NSMutableData dataWithLength:width * height];
            exq_map_image(quantizer, (int)(width * height), pixels, indices.mutableBytes);
            exq_free(quantizer);

            int depth = colors <= 4 ? 2 : (colors <= 16 ? 4 : 8);
            size_t rowBytes = (width * depth + 7) / 8;
            NSMutableData *scanlines = [NSMutableData dataWithLength:(rowBytes + 1) * height];
            uint8_t *rows = scanlines.mutableBytes;
            const uint8_t *mapped = indices.bytes;
            for (size_t y = 0; y < height; y++) {
                uint8_t *row = rows + y * (rowBytes + 1) + 1; // filter type 0
                for (size_t x = 0; x < width; x++) {
                    size_t bit = x * depth;
                    row[bit / 8] |= mapped[y * width + x] << (8 - depth - bit % 8);
                }
            }
            uLongf compressedLength = compressBound((uLong)scanlines.length);
            NSMutableData *compressed = [NSMutableData dataWithLength:compressedLength];
            if (compress2(compressed.mutableBytes, &compressedLength, scanlines.bytes,
                          (uLong)scanlines.length, Z_BEST_COMPRESSION) != Z_OK) return nil;

            NSMutableData *png = [NSMutableData data];
            const uint8_t signature[] = {137, 80, 78, 71, 13, 10, 26, 10};
            [png appendBytes:signature length:sizeof(signature)];
            NSMutableData *header = [NSMutableData data];
            AppendUInt32(header, (uint32_t)width); AppendUInt32(header, (uint32_t)height);
            uint8_t format[] = {depth, 3, 0, 0, 0}; // indexed PNG
            [header appendBytes:format length:sizeof(format)];
            AppendChunk(png, "IHDR", header.bytes, (uint32_t)header.length);
            uint8_t rgb[256 * 3], alpha[256];
            for (int i = 0; i < colors; i++) {
                memcpy(rgb + i * 3, palette + i * 4, 3);
                alpha[i] = palette[i * 4 + 3];
            }
            AppendChunk(png, "PLTE", rgb, colors * 3);
            AppendChunk(png, "tRNS", alpha, colors);
            AppendChunk(png, "IDAT", compressed.bytes, (uint32_t)compressedLength);
            AppendChunk(png, "IEND", NULL, 0);
            if (png.length <= maximumBytes) return png;
        }
    }
    return nil;
}
@end
