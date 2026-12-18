#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface StickerPNGQuantizer : NSObject
+ (nullable NSData *)pngForImage:(UIImage *)image maximumBytes:(NSUInteger)maximumBytes;
@end

NS_ASSUME_NONNULL_END