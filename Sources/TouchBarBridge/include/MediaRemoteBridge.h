#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface PulseMediaInfo : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy, nullable) NSString *bundleIdentifier;
@property (nonatomic, assign) double duration;
@property (nonatomic, assign) double elapsedTime;
@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, strong, nullable) NSData *artworkData;
@end

@interface PulseMediaRemoteBridge : NSObject
+ (void)fetchNowPlayingWithCompletion:(void (^)(PulseMediaInfo * _Nullable info))completion;
+ (void)sendPlayPause;
+ (void)sendNextTrack;
+ (void)sendPreviousTrack;
+ (void)setElapsedTime:(double)seconds;
@end

NS_ASSUME_NONNULL_END
