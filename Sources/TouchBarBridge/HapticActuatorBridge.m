#import "HapticActuatorBridge.h"
#import <dlfcn.h>

typedef CFArrayRef (*MTDeviceCreateListFn)(void);
typedef int (*MTDeviceGetDeviceIDFn)(void *device, uint64_t *deviceID);
typedef CFTypeRef (*MTActuatorCreateFromDeviceIDFn)(uint64_t deviceID);
typedef int (*MTActuatorOpenFn)(CFTypeRef actuator);
typedef int (*MTActuatorActuateFn)(CFTypeRef actuator, SInt32 actuationID, UInt32 arg1, Float32 arg2, Float32 arg3);
typedef int (*MTActuatorCloseFn)(CFTypeRef actuator);

@implementation PulseHapticBridge

static void *MTHandle(void) {
    static void *h = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY);
    });
    return h;
}

static CFTypeRef GetActuator(void) {
    static CFTypeRef cachedActuator = NULL;
    if (cachedActuator) return cachedActuator;

    void *h = MTHandle();
    if (!h) return NULL;

    MTDeviceCreateListFn listFn = (MTDeviceCreateListFn)dlsym(h, "MTDeviceCreateList");
    MTDeviceGetDeviceIDFn getIDFn = (MTDeviceGetDeviceIDFn)dlsym(h, "MTDeviceGetDeviceID");
    MTActuatorCreateFromDeviceIDFn createActFn = (MTActuatorCreateFromDeviceIDFn)dlsym(h, "MTActuatorCreateFromDeviceID");
    MTActuatorOpenFn openFn = (MTActuatorOpenFn)dlsym(h, "MTActuatorOpen");
    if (!listFn || !getIDFn || !createActFn || !openFn) return NULL;

    CFArrayRef list = listFn();
    if (!list) return NULL;

    CFIndex count = CFArrayGetCount(list);
    for (CFIndex i = 0; i < count; i++) {
        void *dev = (void *)CFArrayGetValueAtIndex(list, i);
        uint64_t devID = 0;
        if (getIDFn(dev, &devID) == 0 && devID != 0) {
            CFTypeRef act = createActFn(devID);
            if (act && openFn(act) == 0) {
                cachedActuator = act;
                break;
            }
            if (act) CFRelease(act);
        }
    }
    CFRelease(list);
    return cachedActuator;
}

static void Actuate(SInt32 actuationID) {
    void *h = MTHandle();
    if (!h) return;
    MTActuatorActuateFn actFn = (MTActuatorActuateFn)dlsym(h, "MTActuatorActuate");
    if (!actFn) return;

    CFTypeRef act = GetActuator();
    if (act) {
        actFn(act, actuationID, 0, 0.0f, 0.0f);
    }
}

+ (void)actuateTap {
    // 6 = crisp medium/strong Force Touch click
    Actuate(6);
}

+ (void)actuateSwipe {
    // Double crisp pulse or strong click for swipe
    Actuate(6);
}

+ (void)actuatePurr {
    // Soft subtle Force Touch tick for cat purring
    Actuate(3);
}

@end
