#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface PulseHapticBridge : NSObject
+ (void)actuateTap;
+ (void)actuateSwipe;
+ (void)actuatePurr;
@end

NS_ASSUME_NONNULL_END
