#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface PulseHardwareSnapshot : NSObject
@property (nonatomic, assign) double batteryPercent;
@property (nonatomic, assign) double batteryWatts;      // positive = charging, negative = discharging
@property (nonatomic, assign) double adapterWatts;      // rated adapter wattage if connected
@property (nonatomic, assign) BOOL externalConnected;
@property (nonatomic, assign) BOOL isCharging;
@property (nonatomic, assign) double cpuTempCelsius;    // <= 0 if unavailable
@property (nonatomic, assign) int fan1RPM;              // < 0 if unavailable
@property (nonatomic, assign) int fan2RPM;              // < 0 if unavailable
@end

@interface PulseHardwareSensors : NSObject
+ (PulseHardwareSnapshot *)readSnapshot;
@end

NS_ASSUME_NONNULL_END
