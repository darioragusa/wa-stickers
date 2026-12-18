#import <Foundation/Foundation.h>

/// Writes mono 48 kHz signed 16-bit PCM as an Ogg Opus file; returns NO on failure.
BOOL StickerEncodeOggOpus(const int16_t *samples, NSUInteger count, NSString *path);
