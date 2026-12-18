//
//  YYAnimatedImage.h
//  YYImage <https://github.com/ibireme/YYImage>
//
//  Copyright (c) 2015 ibireme.
//  This source code is licensed under the MIT-style license found in the
//  LICENSE file in the root directory of this source tree.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Protocol implemented by UIImage subclasses that provide frame-based animation.
@protocol YYAnimatedImage <NSObject>
@required
- (NSUInteger)animatedImageFrameCount;
- (NSUInteger)animatedImageLoopCount;
- (NSUInteger)animatedImageBytesPerFrame;
- (nullable UIImage *)animatedImageFrameAtIndex:(NSUInteger)index;
- (NSTimeInterval)animatedImageDurationAtIndex:(NSUInteger)index;

@optional
- (CGRect)animatedImageContentsRectAtIndex:(NSUInteger)index;
@end

NS_ASSUME_NONNULL_END
