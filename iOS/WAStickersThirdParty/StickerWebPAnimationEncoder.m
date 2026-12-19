#import "StickerWebPAnimationEncoder.h"
#import <WebP/encode.h>
#import <WebP/mux.h>

@implementation StickerWebPAnimationEncoder {
    WebPAnimEncoder *_encoder;
    WebPConfig _config;
    int _width;
    int _height;
    BOOL _finished;
}

- (instancetype)initWithWidth:(int)width height:(int)height quality:(float)quality {
    self = [super init];
    if (!self || width <= 0 || height <= 0) return nil;

    WebPAnimEncoderOptions options;
    if (!WebPAnimEncoderOptionsInit(&options) || !WebPConfigInit(&_config)) return nil;
    options.anim_params.loop_count = 0;
    options.minimize_size = 1;
    _config.lossless = 0;
    _config.quality = MAX(0, MIN(100, quality));
    _config.method = 4;
    _config.alpha_quality = 90;
    if (!WebPValidateConfig(&_config)) return nil;
    _encoder = WebPAnimEncoderNew(width, height, &options);
    if (!_encoder) return nil;
    _width = width;
    _height = height;
    return self;
}

- (BOOL)addImage:(UIImage *)image timestampMS:(int)timestampMS {
    CGImageRef source = image.CGImage;
    if (!_encoder || _finished || !source || timestampMS < 0 ||
        CGImageGetWidth(source) != (size_t)_width || CGImageGetHeight(source) != (size_t)_height) return NO;

    NSMutableData *rgba = [NSMutableData dataWithLength:(NSUInteger)_width * (NSUInteger)_height * 4];
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    if (!colorSpace) return NO;
    CGContextRef context = CGBitmapContextCreate(rgba.mutableBytes, _width, _height, 8, (size_t)_width * 4,
                                                 colorSpace, (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (!context) return NO;
    CGContextDrawImage(context, CGRectMake(0, 0, _width, _height), source);
    CGContextRelease(context);

    // WebP expects straight RGBA rather than Core Graphics' premultiplied RGB.
    uint8_t *pixels = rgba.mutableBytes;
    for (size_t i = 0; i < (size_t)_width * (size_t)_height; i++) {
        uint8_t *pixel = pixels + i * 4;
        unsigned alpha = pixel[3];
        if (alpha == 0) pixel[0] = pixel[1] = pixel[2] = 0;
        else if (alpha < 255) {
            for (int c = 0; c < 3; c++) pixel[c] = (uint8_t)MIN(255u, (pixel[c] * 255u + alpha / 2) / alpha);
        }
    }

    WebPPicture picture;
    if (!WebPPictureInit(&picture)) return NO;
    picture.use_argb = 1;
    picture.width = _width;
    picture.height = _height;
    BOOL success = WebPPictureImportRGBA(&picture, pixels, _width * 4) &&
                   WebPAnimEncoderAdd(_encoder, &picture, timestampMS, &_config);
    WebPPictureFree(&picture);
    return success;
}

- (NSData *)finishWithDurationMS:(int)durationMS {
    if (!_encoder || _finished || durationMS <= 0) return nil;
    _finished = YES;
    if (!WebPAnimEncoderAdd(_encoder, NULL, durationMS, NULL)) return nil;
    WebPData encoded;
    WebPDataInit(&encoded);
    if (!WebPAnimEncoderAssemble(_encoder, &encoded)) return nil;
    NSData *result = [NSData dataWithBytes:encoded.bytes length:encoded.size];
    WebPDataClear(&encoded);
    return result;
}

- (void)dealloc {
    if (_encoder) WebPAnimEncoderDelete(_encoder);
}
@end
