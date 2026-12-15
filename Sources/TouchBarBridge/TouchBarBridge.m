#import "TouchBarBridge.h"
#import <dlfcn.h>
#import <objc/message.h>

typedef void (*DFRElementSetControlStripPresenceFn)(NSString *, BOOL);
typedef void (*DFRSystemModalShowsCloseBoxFn)(BOOL);

static void *DFRHandle(void) {
    static void *handle = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        handle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY);
    });
    return handle;
}

static void SetControlStripPresence(NSString *identifier, BOOL present) {
    void *handle = DFRHandle();
    if (!handle) return;
    DFRElementSetControlStripPresenceFn fn = (DFRElementSetControlStripPresenceFn)dlsym(handle, "DFRElementSetControlStripPresenceForIdentifier");
    if (fn) {
        fn(identifier, present);
    }
}

@implementation PulseTouchBarBridge

+ (void)setSystemModalShowsCloseBox:(BOOL)showsCloseBox {
    void *handle = DFRHandle();
    if (!handle) return;
    DFRSystemModalShowsCloseBoxFn fn = (DFRSystemModalShowsCloseBoxFn)dlsym(handle, "DFRSystemModalShowsCloseBoxWhenFrontMost");
    if (fn) {
        fn(showsCloseBox);
    }
}

+ (BOOL)presentSystemModalTouchBar:(NSTouchBar *)touchBar
                        identifier:(NSTouchBarItemIdentifier)identifier {
    Class tbClass = [NSTouchBar class];
    SEL placementSel = NSSelectorFromString(@"presentSystemModalTouchBar:placement:systemTrayItemIdentifier:");
    SEL macOS1014Sel = NSSelectorFromString(@"presentSystemModalTouchBar:systemTrayItemIdentifier:");
    SEL legacySel = NSSelectorFromString(@"presentSystemModalFunctionBar:systemTrayItemIdentifier:");

    [self setSystemModalShowsCloseBox:NO];

    BOOL presented = NO;
    // placement = 0 keeps Control Strip on the right.
    if ([tbClass respondsToSelector:placementSel]) {
        ((void (*)(id, SEL, id, long long, id))objc_msgSend)(tbClass, placementSel, touchBar, 0, identifier);
        presented = YES;
    } else if ([tbClass respondsToSelector:macOS1014Sel]) {
        ((void (*)(id, SEL, id, id))objc_msgSend)(tbClass, macOS1014Sel, touchBar, identifier);
        presented = YES;
    } else if ([tbClass respondsToSelector:legacySel]) {
        ((void (*)(id, SEL, id, id))objc_msgSend)(tbClass, legacySel, touchBar, identifier);
        presented = YES;
    }

    if (presented) {
        [self setSystemModalShowsCloseBox:NO];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setSystemModalShowsCloseBox:NO];
        });
    }
    return presented;
}

+ (void)dismissSystemModalTouchBar:(NSTouchBar *)touchBar {
    Class tbClass = [NSTouchBar class];
    SEL macOS1014Sel = NSSelectorFromString(@"dismissSystemModalTouchBar:");
    SEL legacySel = NSSelectorFromString(@"dismissSystemModalFunctionBar:");

    if ([tbClass respondsToSelector:macOS1014Sel]) {
        ((void (*)(id, SEL, id))objc_msgSend)(tbClass, macOS1014Sel, touchBar);
    } else if ([tbClass respondsToSelector:legacySel]) {
        ((void (*)(id, SEL, id))objc_msgSend)(tbClass, legacySel, touchBar);
    }
}

+ (BOOL)addSystemTrayItem:(NSTouchBarItem *)item
               identifier:(NSTouchBarItemIdentifier)identifier {
    Class itemClass = [NSTouchBarItem class];
    SEL addSel = NSSelectorFromString(@"addSystemTrayItem:");
    if (![itemClass respondsToSelector:addSel]) {
        return NO;
    }
    ((void (*)(id, SEL, id))objc_msgSend)(itemClass, addSel, item);
    SetControlStripPresence(identifier, YES);
    return YES;
}

+ (void)removeSystemTrayItem:(NSTouchBarItem *)item
                  identifier:(NSTouchBarItemIdentifier)identifier {
    SetControlStripPresence(identifier, NO);
    Class itemClass = [NSTouchBarItem class];
    SEL removeSel = NSSelectorFromString(@"removeSystemTrayItem:");
    if ([itemClass respondsToSelector:removeSel]) {
        ((void (*)(id, SEL, id))objc_msgSend)(itemClass, removeSel, item);
    }
}

@end
