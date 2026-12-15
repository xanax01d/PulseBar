#import "SystemAudioTapBridge.h"
#import <CoreAudio/CoreAudio.h>
#import <dlfcn.h>
#import <objc/message.h>

typedef id (*InitTapFn)(id, SEL, NSArray *) NS_RETURNS_RETAINED;
typedef OSStatus (*CreateProcessTapFn)(id description, AudioObjectID *outTapID);
typedef OSStatus (*DestroyProcessTapFn)(AudioObjectID tapID);

static const AudioObjectPropertySelector kTapPropertyUID = 'tuid';

@interface PulseSystemAudioTap ()
@property (nonatomic, assign) AudioObjectID tapID;
@property (nonatomic, assign) AudioObjectID aggregateDeviceID;
@property (nonatomic, assign) AudioDeviceIOProcID _Nullable ioProcID;
@end

@implementation PulseSystemAudioTap

- (instancetype)init {
    self = [super init];
    if (self) {
        _tapID = kAudioObjectUnknown;
        _aggregateDeviceID = kAudioObjectUnknown;
    }
    return self;
}

- (void)dealloc {
    [self stop];
    [super dealloc];
}

- (BOOL)startWithSampleHandler:(PulseAudioSamplesBlock)handler {
    [self stop];

    CreateProcessTapFn createTap = (CreateProcessTapFn)dlsym(RTLD_DEFAULT, "AudioHardwareCreateProcessTap");
    Class tapClass = NSClassFromString(@"CATapDescription");
    SEL initSel = NSSelectorFromString(@"initStereoGlobalTapButExcludeProcesses:");
    if (!createTap || !tapClass || ![tapClass instancesRespondToSelector:initSel]) {
        return NO;
    }

    InitTapFn initFn = (InitTapFn)objc_msgSend;
    id desc = initFn([tapClass alloc], initSel, @[]);
    if (!desc) return NO;

    @try {
        [desc setValue:@(0) forKey:@"muteBehavior"];
        [desc setValue:@"PulseBarVisualizerTap" forKey:@"name"];
    } @catch (NSException *ex) {
    }

    AudioObjectID newTapID = kAudioObjectUnknown;
    OSStatus createStatus = createTap(desc, &newTapID);
    [desc release];
    if (createStatus != noErr || newTapID == kAudioObjectUnknown) {
        return NO;
    }
    _tapID = newTapID;

    CFTypeRef tapUIDRef = NULL;
    UInt32 uidSize = sizeof(CFTypeRef);
    AudioObjectPropertyAddress uidAddr = {
        kTapPropertyUID,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectGetPropertyData(newTapID, &uidAddr, 0, NULL, &uidSize, &tapUIDRef) != noErr || !tapUIDRef) {
        [self stop];
        return NO;
    }
    if (CFGetTypeID(tapUIDRef) != CFStringGetTypeID()) {
        [self stop];
        return NO;
    }
    NSString *uidString = [NSString stringWithString:(__bridge NSString *)tapUIDRef];

    AudioDeviceID outDev = kAudioObjectUnknown;
    UInt32 outSz = sizeof(outDev);
    AudioObjectPropertyAddress outAddr = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    AudioObjectGetPropertyData(kAudioObjectSystemObject, &outAddr, 0, NULL, &outSz, &outDev);

    CFStringRef outUIDRef = NULL;
    UInt32 ouidSz = sizeof(outUIDRef);
    AudioObjectPropertyAddress ouidAddr = {
        kAudioDevicePropertyDeviceUID,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    if (outDev == kAudioObjectUnknown || AudioObjectGetPropertyData(outDev, &ouidAddr, 0, NULL, &ouidSz, &outUIDRef) != noErr || !outUIDRef) {
        [self stop];
        return NO;
    }
    NSString *outUID = [NSString stringWithString:(__bridge NSString *)outUIDRef];

    NSDictionary *aggDesc = @{
        @kAudioAggregateDeviceNameKey: @"PulseBarTapAggregate",
        @kAudioAggregateDeviceUIDKey: [[NSUUID UUID] UUIDString],
        @kAudioAggregateDeviceMainSubDeviceKey: outUID,
        @kAudioAggregateDeviceSubDeviceListKey: @[ @{ @kAudioSubDeviceUIDKey: outUID } ],
        @kAudioAggregateDeviceIsPrivateKey: @YES,
        @kAudioAggregateDeviceIsStackedKey: @NO,
        @"tapautostart": @YES,
        @"taps": @[
            @{
                @"uid": uidString,
                @"drift": @YES
            }
        ]
    };

    AudioObjectID aggID = kAudioObjectUnknown;
    if (AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)aggDesc, &aggID) != noErr || aggID == kAudioObjectUnknown) {
        [self stop];
        return NO;
    }
    _aggregateDeviceID = aggID;

    AudioDeviceIOProcID procID = NULL;
    PulseAudioSamplesBlock copiedHandler = [handler copy];
    OSStatus err = AudioDeviceCreateIOProcIDWithBlock(&procID, aggID, NULL, ^(const AudioTimeStamp *inNow,
                                                                               const AudioBufferList *inInputData,
                                                                               const AudioTimeStamp *inInputTime,
                                                                               AudioBufferList *outOutputData,
                                                                               const AudioTimeStamp *inOutputTime) {
        if (!inInputData || inInputData->mNumberBuffers == 0) return;
        const AudioBuffer *buf = &inInputData->mBuffers[0];
        if (!buf->mData || buf->mDataByteSize == 0) return;
        int floatCount = (int)(buf->mDataByteSize / sizeof(float));
        int channels = MAX(1, (int)buf->mNumberChannels);
        copiedHandler((const float *)buf->mData, floatCount / channels, channels);
    });
    [copiedHandler release];

    if (err != noErr || !procID) {
        [self stop];
        return NO;
    }
    _ioProcID = procID;

    if (AudioDeviceStart(aggID, procID) != noErr) {
        [self stop];
        return NO;
    }

    Float64 sr = 48000.0;
    UInt32 srSize = sizeof(sr);
    AudioObjectPropertyAddress srAddr = {
        kAudioDevicePropertyNominalSampleRate,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectGetPropertyData(outDev, &srAddr, 0, NULL, &srSize, &sr) == noErr && sr > 8000.0) {
        _sampleRate = sr;
    } else {
        _sampleRate = 48000.0;
    }
    return YES;
}

- (void)stop {
    if (_ioProcID && _aggregateDeviceID != kAudioObjectUnknown) {
        AudioDeviceStop(_aggregateDeviceID, _ioProcID);
        AudioDeviceDestroyIOProcID(_aggregateDeviceID, _ioProcID);
        _ioProcID = NULL;
    }
    if (_aggregateDeviceID != kAudioObjectUnknown) {
        AudioHardwareDestroyAggregateDevice(_aggregateDeviceID);
        _aggregateDeviceID = kAudioObjectUnknown;
    }
    if (_tapID != kAudioObjectUnknown) {
        DestroyProcessTapFn destroyTap = (DestroyProcessTapFn)dlsym(RTLD_DEFAULT, "AudioHardwareDestroyProcessTap");
        if (destroyTap) {
            destroyTap(_tapID);
        }
        _tapID = kAudioObjectUnknown;
    }
}

@end
