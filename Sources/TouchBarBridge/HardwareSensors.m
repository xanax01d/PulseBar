#import "HardwareSensors.h"
#import <IOKit/IOKitLib.h>

// AppleSMC kernel user-client definitions
#define KERNEL_INDEX_SMC 2
#define SMC_CMD_READ_KEYINFO 9
#define SMC_CMD_READ_BYTES 5

typedef struct {
    char major;
    char minor;
    char build;
    char reserved[1];
    UInt16 release;
} SMCKeyData_vers_t;

typedef struct {
    UInt16 version;
    UInt16 length;
    UInt32 cpuPLimit;
    UInt32 gpuPLimit;
    UInt32 memPLimit;
} SMCKeyData_pLimitData_t;

typedef struct {
    UInt32 dataSize;
    UInt32 dataType;
    char dataAttributes;
} SMCKeyData_keyInfo_t;

typedef char SMCBytes_t[32];

typedef struct {
    UInt32 key;
    SMCKeyData_vers_t vers;
    SMCKeyData_pLimitData_t pLimitData;
    SMCKeyData_keyInfo_t keyInfo;
    char result;
    char status;
    char data8;
    UInt32 data32;
    SMCBytes_t bytes;
} SMCKeyData_t;

typedef struct {
    char key[5];
    UInt32 dataSize;
    char dataType[5];
    SMCBytes_t bytes;
} SMCVal_t;

static UInt32 StrToUInt32(const char *str) {
    return ((UInt32)str[0] << 24) | ((UInt32)str[1] << 16) | ((UInt32)str[2] << 8) | (UInt32)str[3];
}

static void UInt32ToStr(char *str, UInt32 val) {
    str[0] = (char)((val >> 24) & 0xFF);
    str[1] = (char)((val >> 16) & 0xFF);
    str[2] = (char)((val >> 8) & 0xFF);
    str[3] = (char)(val & 0xFF);
    str[4] = '\0';
}

static io_connect_t OpenSMC(void) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return IO_OBJECT_NULL;
    io_connect_t conn = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceOpen(service, mach_task_self(), 0, &conn);
    IOObjectRelease(service);
    if (kr != kIOReturnSuccess) return IO_OBJECT_NULL;
    return conn;
}

static BOOL ReadSMCKey(io_connect_t conn, const char *key, SMCVal_t *val) {
    if (conn == IO_OBJECT_NULL) return NO;
    memset(val, 0, sizeof(SMCVal_t));
    strncpy(val->key, key, 4);

    SMCKeyData_t input;
    SMCKeyData_t output;
    memset(&input, 0, sizeof(SMCKeyData_t));
    memset(&output, 0, sizeof(SMCKeyData_t));

    input.key = StrToUInt32(key);
    input.data8 = SMC_CMD_READ_KEYINFO;

    size_t outSize = sizeof(SMCKeyData_t);
    kern_return_t kr = IOConnectCallStructMethod(conn, KERNEL_INDEX_SMC, &input, sizeof(SMCKeyData_t), &output, &outSize);
    if (kr != kIOReturnSuccess || output.keyInfo.dataSize == 0) return NO;

    val->dataSize = output.keyInfo.dataSize;
    UInt32ToStr(val->dataType, output.keyInfo.dataType);

    memset(&input, 0, sizeof(SMCKeyData_t));
    input.key = StrToUInt32(key);
    input.keyInfo.dataSize = val->dataSize;
    input.data8 = SMC_CMD_READ_BYTES;

    memset(&output, 0, sizeof(SMCKeyData_t));
    outSize = sizeof(SMCKeyData_t);
    kr = IOConnectCallStructMethod(conn, KERNEL_INDEX_SMC, &input, sizeof(SMCKeyData_t), &output, &outSize);
    if (kr != kIOReturnSuccess) return NO;

    memcpy(val->bytes, output.bytes, MIN(val->dataSize, (UInt32)32));
    return YES;
}

static double DecodeSMCDouble(const SMCVal_t *val) {
    if (strcmp(val->dataType, "sp78") == 0 && val->dataSize == 2) {
        int16_t raw = ((int16_t)(int8_t)val->bytes[0] << 8) | (uint8_t)val->bytes[1];
        return (double)raw / 256.0;
    }
    if (strcmp(val->dataType, "fpe2") == 0 && val->dataSize == 2) {
        uint16_t raw = ((uint16_t)(uint8_t)val->bytes[0] << 8) | (uint8_t)val->bytes[1];
        return (double)raw / 4.0;
    }
    if (strcmp(val->dataType, "flt ") == 0 && val->dataSize == 4) {
        float f = 0;
        memcpy(&f, val->bytes, 4);
        return (double)f;
    }
    if (strcmp(val->dataType, "ui8 ") == 0 && val->dataSize == 1) {
        return (double)(uint8_t)val->bytes[0];
    }
    if (strcmp(val->dataType, "ui16") == 0 && val->dataSize == 2) {
        uint16_t raw = ((uint16_t)(uint8_t)val->bytes[0] << 8) | (uint8_t)val->bytes[1];
        return (double)raw;
    }
    return -1.0;
}

@implementation PulseHardwareSnapshot
@end

@implementation PulseHardwareSensors

+ (PulseHardwareSnapshot *)readSnapshot {
    PulseHardwareSnapshot *snap = [[PulseHardwareSnapshot alloc] init];
    snap.cpuTempCelsius = -1.0;
    snap.fan1RPM = -1;
    snap.fan2RPM = -1;

    // 1. Read AppleSmartBattery
    io_service_t batService = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"));
    if (batService) {
        CFMutableDictionaryRef props = NULL;
        if (IORegistryEntryCreateCFProperties(batService, &props, kCFAllocatorDefault, 0) == kIOReturnSuccess && props) {
            NSDictionary *dict = (__bridge_transfer NSDictionary *)props;

            NSNumber *voltageNum = dict[@"Voltage"];
            NSNumber *ampNum = dict[@"InstantAmperage"] ?: dict[@"Amperage"];
            NSNumber *extNum = dict[@"ExternalConnected"];
            NSNumber *chgNum = dict[@"IsCharging"];

            snap.externalConnected = [extNum boolValue];
            snap.isCharging = [chgNum boolValue];

            if (voltageNum && ampNum) {
                double volts = [voltageNum doubleValue] / 1000.0;
                int64_t signedAmps = (int64_t)[ampNum unsignedLongLongValue];
                double amps = (double)signedAmps / 1000.0;
                snap.batteryWatts = volts * amps;
            }

            NSDictionary *adapter = dict[@"AdapterDetails"];
            if ([adapter isKindOfClass:[NSDictionary class]] && adapter[@"Watts"]) {
                snap.adapterWatts = [adapter[@"Watts"] doubleValue];
            }

            NSDictionary *batData = dict[@"BatteryData"];
            if ([batData isKindOfClass:[NSDictionary class]] && batData[@"UISoc"]) {
                snap.batteryPercent = [batData[@"UISoc"] doubleValue];
            } else {
                double cur = [dict[@"CurrentCapacity"] doubleValue];
                double max = [dict[@"MaxCapacity"] doubleValue];
                if (max > 0) snap.batteryPercent = (cur / max) * 100.0;
            }
        }
        IOObjectRelease(batService);
    }

    // 2. Read AppleSMC (CPU temp + Fan RPM)
    io_connect_t smc = OpenSMC();
    if (smc != IO_OBJECT_NULL) {
        const char *tempKeys[] = {"TC0P", "TC0D", "TC0E", "TC0F", "TCXC"};
        for (int i = 0; i < 5; i++) {
            SMCVal_t val;
            if (ReadSMCKey(smc, tempKeys[i], &val)) {
                double t = DecodeSMCDouble(&val);
                if (t > 10.0 && t < 120.0) {
                    snap.cpuTempCelsius = t;
                    break;
                }
            }
        }

        SMCVal_t fNumVal;
        int fanCount = 0;
        if (ReadSMCKey(smc, "FNum", &fNumVal)) {
            fanCount = (int)DecodeSMCDouble(&fNumVal);
        }

        if (fanCount >= 1) {
            SMCVal_t f0;
            if (ReadSMCKey(smc, "F0Ac", &f0)) {
                double rpm = DecodeSMCDouble(&f0);
                if (rpm >= 0) snap.fan1RPM = (int)llround(rpm);
            }
        }
        if (fanCount >= 2) {
            SMCVal_t f1;
            if (ReadSMCKey(smc, "F1Ac", &f1)) {
                double rpm = DecodeSMCDouble(&f1);
                if (rpm >= 0) snap.fan2RPM = (int)llround(rpm);
            }
        }
        IOServiceClose(smc);
    }

    return snap;
}

@end
