#import "MediaRemoteBridge.h"
#import <AppKit/AppKit.h>
#import <IOKit/hidsystem/ev_keymap.h>
#import <dlfcn.h>

typedef void (*MRGetNowPlayingInfoFn)(dispatch_queue_t queue, void (^completion)(NSDictionary *info));
typedef void (*MRGetIsPlayingFn)(dispatch_queue_t queue, void (^completion)(BOOL isPlaying));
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
        info.duration = [dict[@"kMRMediaRemoteNowPlayingInfoDuration"] doubleValue];
        info.elapsedTime = [dict[@"kMRMediaRemoteNowPlayingInfoElapsedTime"] doubleValue];
        if ([dict[@"kMRMediaRemoteNowPlayingInfoArtworkData"] isKindOfClass:[NSData class]]) {
            info.artworkData = dict[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
        }

        if (getPlaying) {
            getPlaying(q, ^(BOOL playing) {
                info.isPlaying = playing;
                completion(info);
            });
        } else {
            NSNumber *rate = dict[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
            info.isPlaying = rate ? ([rate doubleValue] > 0.0) : NO;
            completion(info);
        }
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
