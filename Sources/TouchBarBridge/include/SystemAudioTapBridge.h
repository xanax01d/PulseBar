#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^PulseAudioSamplesBlock)(const float *samples, int frameCount, int channels);

@interface PulseSystemAudioTap : NSObject
@property (nonatomic, readonly) double sampleRate;
- (BOOL)startWithSampleHandler:(PulseAudioSamplesBlock)handler;
- (void)stop;
@end

NS_ASSUME_NONNULL_END
