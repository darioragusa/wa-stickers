#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Incremental WebP animation encoder; timestamps are in milliseconds.
@interface StickerWebPAnimationEncoder : NSObject
- (nullable instancetype)initWithWidth:(int)width height:(int)height quality:(float)quality;
- (BOOL)addImage:(UIImage *)image timestampMS:(int)timestampMS;
- (nullable NSData *)finishWithDurationMS:(int)durationMS;
@end

NS_ASSUME_NONNULL_END
