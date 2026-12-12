//
//  UZVehicleStatus.m
//

#import "UZVehicleStatus.h"

@implementation UZBatteryCellInfo
@end

@implementation UZVehicleStatus

#pragma mark - JSON 反序列化

+ (instancetype)modelWithDictionary:(NSDictionary<NSString *, id> *)dict {
    UZVehicleStatus *m = [UZVehicleStatus new];

    // 使用 safe 取值：NSNumber 可能有 null，统一经如下转换避免崩溃。
    m.online       = [dict[@"online"] boolValue];
    m.model        = dict[@"model"] ?: @"UNI-Z";
    m.vin          = dict[@"vin"] ?: @"";
    m.sohConfidence= dict[@"sohConfidence"] ?: @"中";
    m.lastUpdatedAt= [self dateFromString:dict[@"lastUpdatedAt"]];
    m.telemetryAt  = [self dateFromString:dict[@"telemetryAt"]];

    m.soc              = [dict[@"soc"] integerValue];
    m.remainingEnergyKWh = [dict[@"remainingEnergyKWh"] doubleValue];
    m.totalRangeKm     = [dict[@"totalRangeKm"] integerValue];
    m.fuelRangeKm      = [dict[@"fuelRangeKm"] integerValue];
    m.electricRangeKm  = [dict[@"electricRangeKm"] integerValue];
    m.fuelEstimateL    = [dict[@"fuelEstimateL"] doubleValue];
    m.fuelLowL         = [dict[@"fuelLowL"] doubleValue];
    m.fuelHighL        = [dict[@"fuelHighL"] doubleValue];
    m.consumptionPer100= [dict[@"consumptionPer100"] doubleValue];
    m.soh              = [dict[@"soh"] integerValue];

    // 嵌套模型：仅在存在 cell 字典时构建，避免脏数据导致层级异常。
    NSDictionary *cell = dict[@"cell"];
    if ([cell isKindOfClass:[NSDictionary class]]) {
        UZBatteryCellInfo *info = [UZBatteryCellInfo new];
        info.maxVoltage       = [cell[@"maxVoltage"] doubleValue];
        info.minVoltage       = [cell[@"minVoltage"] doubleValue];
        info.outlierIndex     = [cell[@"outlierIndex"] integerValue];
        info.outlierDeltaMv   = [cell[@"outlierDeltaMv"] integerValue];
        info.consistencyScore = [cell[@"consistencyScore"] integerValue];
        info.packDeltaMv      = [cell[@"packDeltaMv"] doubleValue];
        info.stdDevMv         = [cell[@"stdDevMv"] doubleValue];
        info.cellCount        = [cell[@"cellCount"] integerValue];
        info.packVoltage      = [cell[@"packVoltage"] doubleValue];
        info.temperatureRange = cell[@"temperatureRange"];
        m.cellInfo = info;
    }

    m.speedKmh     = [dict[@"speedKmh"] doubleValue];
    m.gear         = [dict[@"gear"] integerValue];
    m.parkingBrake = dict[@"parkingBrake"] ?: @"拉起";
    m.engineState  = dict[@"engineState"] ?: @"熄火";
    m.coolantTemp  = [dict[@"coolantTemp"] doubleValue];
    m.cabinTemp    = [dict[@"cabinTemp"] doubleValue];
    m.outsideTemp  = [dict[@"outsideTemp"] doubleValue];
    m.acSetTemp    = [dict[@"acSetTemp"] doubleValue];
    m.lastIgnitionAt = [self dateFromString:dict[@"lastIgnitionAt"]];

    m.tpFrontLeft  = [dict[@"tpFrontLeft"] integerValue];
    m.tpFrontRight = [dict[@"tpFrontRight"] integerValue];
    m.tpRearLeft   = [dict[@"tpRearLeft"] integerValue];
    m.tpRearRight  = [dict[@"tpRearRight"] integerValue];

    m.odometerKm   = [dict[@"odometerKm"] integerValue];
    m.nextServiceKm= [dict[@"nextServiceKm"] integerValue];
    m.satelliteCount = [dict[@"satelliteCount"] integerValue];
    m.signalDbm    = [dict[@"signalDbm"] integerValue];

    return m;
}

#pragma mark - Demo 数据（与视觉稿一致）

+ (instancetype)demoStatus {
    NSDate *now = [NSDate date];
    UZVehicleStatus *m = [UZVehicleStatus new];
    m.online = YES;
    m.model = @"UNI-Z";
    m.vin = @"LS6XXXXXXXXXXXXXX";
    m.sohConfidence = @"高 · 充电中";
    m.telemetryAt = [now dateByAddingTimeInterval:-32 * 60];
    m.lastUpdatedAt = [now dateByAddingTimeInterval:-32 * 60 + 6];

    m.soc = 21;
    m.remainingEnergyKWh = 3.9;
    m.totalRangeKm = 460;
    m.fuelRangeKm = 460;
    m.electricRangeKm = 5;
    m.fuelEstimateL = 22.5;
    m.fuelLowL = 12.7;
    m.fuelHighL = 39.6;
    m.consumptionPer100 = 8.6;
    m.soh = 88;

    UZBatteryCellInfo *c = [UZBatteryCellInfo new];
    c.maxVoltage = 3.216; c.minVoltage = 3.093;
    c.outlierIndex = 112; c.outlierDeltaMv = -117;
    c.consistencyScore = 64;
    c.packDeltaMv = 17; c.stdDevMv = 3.5;
    c.cellCount = 112; c.packVoltage = 359.4;
    c.temperatureRange = @"12–13°C";
    m.cellInfo = c;

    m.speedKmh = 0; m.gear = 7; m.parkingBrake = @"拉起";
    m.engineState = @"熄火 / 23°C";
    m.cabinTemp = 19; m.outsideTemp = 8; m.acSetTemp = 23;
    m.lastIgnitionAt = [self dateFromString:@"2026-11-26 17:56:34"];

    m.tpFrontLeft = 223; m.tpFrontRight = 219;
    m.tpRearLeft = 221;  m.tpRearRight = 220;

    m.odometerKm = 1805; m.nextServiceKm = 5000;
    m.satelliteCount = 35; m.signalDbm = -102;
    return m;
}

#pragma mark - 工具

/// 解析服务器时间字符串（ISO8601 / yyyy-MM-dd HH:mm:ss）。
/// 使用 NSISO8601DateFormatter（iOS 10+）优先，失败后降级为 NSDateFormatter。
+ (NSDate * _Nullable)dateFromString:(NSString * _Nullable)string {
    if (!string) return nil;
    static NSDateFormatter *fmt;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        fmt = [NSDateFormatter new];
        fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    });
    return [fmt dateFromString:string];
}

- (NSString *)freshnessDescription {
    if (!self.telemetryAt) return @"—";
    NSTimeInterval delta = [[NSDate date] timeIntervalSinceDate:self.telemetryAt];
    NSInteger minutes = MAX(0, (NSInteger)(delta / 60.0));
    if (minutes < 1)  return @"刚刚";
    if (minutes < 60) return [NSString stringWithFormat:@"%ld 分钟前", (long)minutes];
    NSInteger hours = minutes / 60;
    if (hours < 24)   return [NSString stringWithFormat:@"%ld 小时前", (long)hours];
    return [NSString stringWithFormat:@"%ld 天前", (long)(hours / 24)];
}

@end
