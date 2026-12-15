#import <AppKit/AppKit.h>
#import "HardwareSensors.h"
#import "MediaRemoteBridge.h"
#import "SystemAudioTapBridge.h"
#import "HapticActuatorBridge.h"

NS_ASSUME_NONNULL_BEGIN

@interface PulseTouchBarBridge : NSObject

/// Presents a system-wide modal Touch Bar overlay above all applications.
+ (BOOL)presentSystemModalTouchBar:(NSTouchBar *)touchBar
                        identifier:(NSTouchBarItemIdentifier)identifier;

/// Dismisses the currently presented system modal Touch Bar.
+ (void)dismissSystemModalTouchBar:(NSTouchBar *)touchBar;

/// Registers a Touch Bar item in the macOS Control Strip tray.
+ (BOOL)addSystemTrayItem:(NSTouchBarItem *)item
               identifier:(NSTouchBarItemIdentifier)identifier;

/// Removes a Touch Bar item from the macOS Control Strip tray.
+ (void)removeSystemTrayItem:(NSTouchBarItem *)item
                  identifier:(NSTouchBarItemIdentifier)identifier;

/// Minimizes the Control Strip so the custom modal bar takes full width.
+ (void)setSystemModalShowsCloseBox:(BOOL)showsCloseBox;

@end

NS_ASSUME_NONNULL_END
