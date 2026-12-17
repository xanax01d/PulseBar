#import "MediaRemoteBridge.h"
#import <AppKit/AppKit.h>
#import <IOKit/hidsystem/ev_keymap.h>
#import <dlfcn.h>

typedef void (*MRGetNowPlayingInfoFn)(dispatch_queue_t queue, void (^completion)(NSDictionary *info));
typedef void (*MRGetIsPlayingFn)(dispatch_queue_t queue, void (^completion)(BOOL isPlaying));
typedef void (*MRGetNowPlayingClientFn)(dispatch_queue_t queue, void (^completion)(id _Nullable client));
typedef NSString * _Nullable (*MRNowPlayingClientGetBundleIdentifierFn)(id client);
typedef BOOL (*MRSendCommandFn)(int command, NSDictionary * _Nullable options);
typedef void (*MRSetElapsedTimeFn)(double elapsedTime);

// MRCommand values
static const int kMRPlayPause = 2;
static const int kMRNextTrack = 4;
static const int kMRPrevTrack = 5;

static void *MRHandle(void) {
    static void *handle = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    });
    return handle;
}

static void PostMediaKey(int keyCode) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSEvent *down = [NSEvent otherEventWithType:NSEventTypeSystemDefined
                                           location:NSZeroPoint
                                      modifierFlags:0xa00
                                          timestamp:0
                                       windowNumber:0
                                            context:nil
                                            subtype:8
                                              data1:((keyCode << 16) | (0xa << 8))
                                              data2:-1];
        NSEvent *up = [NSEvent otherEventWithType:NSEventTypeSystemDefined
                                         location:NSZeroPoint
                                    modifierFlags:0xb00
                                        timestamp:0
                                     windowNumber:0
                                          context:nil
                                          subtype:8
                                            data1:((keyCode << 16) | (0xb << 8))
                                            data2:-1];
        CGEventPost(kCGHIDEventTap, [down CGEvent]);
        CGEventPost(kCGHIDEventTap, [up CGEvent]);
    });
}

@implementation PulseMediaInfo
@end

@implementation PulseMediaRemoteBridge

+ (void)fetchNowPlayingWithCompletion:(void (^)(PulseMediaInfo * _Nullable))completion {
    void *h = MRHandle();
    if (!h) {
        completion(nil);
        return;
    }

    MRGetNowPlayingInfoFn getInfo = (MRGetNowPlayingInfoFn)dlsym(h, "MRMediaRemoteGetNowPlayingInfo");
    MRGetIsPlayingFn getPlaying = (MRGetIsPlayingFn)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    MRGetNowPlayingClientFn getClient = (MRGetNowPlayingClientFn)dlsym(h, "MRMediaRemoteGetNowPlayingClient");
    MRNowPlayingClientGetBundleIdentifierFn getBundleID = (MRNowPlayingClientGetBundleIdentifierFn)dlsym(h, "MRNowPlayingClientGetBundleIdentifier");

    if (!getInfo) {
        completion(nil);
        return;
    }

    dispatch_queue_t q = dispatch_get_global_queue(QOS_CLASS_UTILITY, 0);
    getInfo(q, ^(NSDictionary *dict) {
        NSString *title = dict[@"kMRMediaRemoteNowPlayingInfoTitle"];
        if (![title isKindOfClass:[NSString class]] || title.length == 0) {
            completion(nil);
            return;
        }

        PulseMediaInfo *info = [[PulseMediaInfo alloc] init];
        info.title = title;
        info.artist = [dict[@"kMRMediaRemoteNowPlayingInfoArtist"] isKindOfClass:[NSString class]]
            ? dict[@"kMRMediaRemoteNowPlayingInfoArtist"]
            : @"";
        double duration = [dict[@"kMRMediaRemoteNowPlayingInfoDuration"] doubleValue];
        double baseElapsed = [dict[@"kMRMediaRemoteNowPlayingInfoElapsedTime"] doubleValue];
        NSDate *timestamp = [dict[@"kMRMediaRemoteNowPlayingInfoTimestamp"] isKindOfClass:[NSDate class]]
            ? dict[@"kMRMediaRemoteNowPlayingInfoTimestamp"]
            : nil;
        NSNumber *rateNum = [dict[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] isKindOfClass:[NSNumber class]]
            ? dict[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"]
            : nil;

        info.duration = duration;
        if ([dict[@"kMRMediaRemoteNowPlayingInfoArtworkData"] isKindOfClass:[NSData class]]) {
            info.artworkData = dict[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
        }

        dispatch_group_t group = dispatch_group_create();

        if (getPlaying) {
            dispatch_group_enter(group);
            getPlaying(q, ^(BOOL playing) {
                info.isPlaying = playing;
                dispatch_group_leave(group);
            });
        } else {
            info.isPlaying = rateNum ? ([rateNum doubleValue] > 0.0) : NO;
        }

        if (getClient) {
            dispatch_group_enter(group);
            getClient(q, ^(id _Nullable client) {
                if (client) {
                    NSString *bid = nil;
                    if (getBundleID) {
                        bid = getBundleID(client);
                    }
                    if (!bid && [client respondsToSelector:@selector(bundleIdentifier)]) {
                        bid = [client performSelector:@selector(bundleIdentifier)];
                    }
                    if ([bid isKindOfClass:[NSString class]] && bid.length > 0) {
                        info.bundleIdentifier = bid;
                    }
                }
                dispatch_group_leave(group);
            });
        }

        dispatch_group_notify(group, q, ^{
            double adjusted = baseElapsed;
            if (info.isPlaying && timestamp) {
                double rate = rateNum ? [rateNum doubleValue] : 1.0;
                if (rate <= 0.0) { rate = 1.0; }
                NSTimeInterval delta = [[NSDate date] timeIntervalSinceDate:timestamp];
                if (delta > 0.0) {
                    adjusted += delta * rate;
                }
            }
            if (duration > 0.0 && adjusted > duration) {
                adjusted = duration;
            }
            if (adjusted < 0.0) {
                adjusted = 0.0;
            }
            info.elapsedTime = adjusted;
            completion(info);
        });
    });
}

+ (void)sendPlayPause {
    void *h = MRHandle();
    MRSendCommandFn fn = h ? (MRSendCommandFn)dlsym(h, "MRMediaRemoteSendCommand") : NULL;
    if (!fn || !fn(kMRPlayPause, nil)) {
        PostMediaKey(NX_KEYTYPE_PLAY);
    }
}

+ (void)sendNextTrack {
    void *h = MRHandle();
    MRSendCommandFn fn = h ? (MRSendCommandFn)dlsym(h, "MRMediaRemoteSendCommand") : NULL;
    if (!fn || !fn(kMRNextTrack, nil)) {
        PostMediaKey(NX_KEYTYPE_NEXT);
    }
}

+ (void)sendPreviousTrack {
    void *h = MRHandle();
    MRSendCommandFn fn = h ? (MRSendCommandFn)dlsym(h, "MRMediaRemoteSendCommand") : NULL;
    if (!fn || !fn(kMRPrevTrack, nil)) {
        PostMediaKey(NX_KEYTYPE_PREVIOUS);
    }
}

+ (void)setElapsedTime:(double)seconds {
    void *h = MRHandle();
    MRSetElapsedTimeFn fn = h ? (MRSetElapsedTimeFn)dlsym(h, "MRMediaRemoteSetElapsedTime") : NULL;
    if (fn) {
        fn(seconds);
    }
}

@end
