#import "UZVehicleStatus+Live.h"
#import "CCEstimator.h"

static double N(id v, double d) {
    if ([v respondsToSelector:@selector(doubleValue)]) return [v doubleValue];
    return d;
}
static NSDate *ParseDate(NSString *str) {
    if (![str isKindOfClass:NSString.class] || str.length < 19) return nil;
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [NSDateFormatter new];
        fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.timeZone = [NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
    });
    return [fmt dateFromString:[str substringToIndex:19]];
}
static NSString *S(id v, NSString *d) {
    if ([v isKindOfClass:NSString.class] && [v length]) return v;
    return d;
}

@implementation UZVehicleStatus (Live)

+ (instancetype)statusFromData:(NSDictionary *)data
                      location:(NSDictionary *)loc
                        online:(BOOL)online
                        detail:(NSDictionary *)detail {
    if (![data isKindOfClass:NSDictionary.class] || !data.count) return nil;

    UZVehicleStatus *m = [UZVehicleStatus new];
    m.online = online;
    m.model = S(detail[@"carName"], S(detail[@"seriesName"], @"UNI-Z"));
    m.vin = S(data[@"vin"], S(detail[@"vin"], @"—"));

    m.lastUpdatedAt = ParseDate(S(data[@"lastUpdatedTime"], S(data[@"serverTime"], nil)));
    m.telemetryAt = ParseDate(S(data[@"gpsTime"], nil));

    // 电量与续航
    m.soc = (NSInteger)lround(N(data[@"socDsp"], N(data[@"soc"], 0)));
    // remainPower 实测是百分比（33.0 与 socDsp=33 一致），不是 kWh；
    // 按 18.4 kWh 可用电量折算。若某些车型直接给 kWh（≤ 容量），则优先用原值。
    double remainRaw = N(data[@"remainPower"], -1);
    m.remainingEnergyKWh = 18.4 * m.soc / 100.0;
    if (remainRaw > 0 && remainRaw <= 18.4 * 1.2) m.remainingEnergyKWh = remainRaw;

    NSDictionary *rg = [CCEstimator range:data];
    m.totalRangeKm = (NSInteger)lround([rg[@"totalMile"] doubleValue]);
    m.electricRangeKm = (NSInteger)lround([rg[@"powerMile"] doubleValue]);
    m.fuelRangeKm = (NSInteger)lround([rg[@"oilMile"] doubleValue]);

    NSDictionary *fl = [CCEstimator fuel:data];
    m.fuelEstimateL = [fl[@"liters"] doubleValue];
    m.fuelLowL = [fl[@"lo"] doubleValue];
    m.fuelHighL = [fl[@"hi"] doubleValue];
    // 车机表显油耗；为 0 表示本次未上报，不能用估算值冒充表显。
    m.consumptionPer100 = N(data[@"fuelConsumption100km"], 0);

    NSDictionary *soh = [CCEstimator batterySOH:data];
    m.soh = [soh[@"soh"] integerValue];
    m.sohConfidence = S(soh[@"confidence"], @"—");
    m.sohPlatformMv = [soh[@"platformMv"] doubleValue];
    m.sohExpectV = [soh[@"expect"] doubleValue];
    m.sohBasis = S(soh[@"basis"], @"");

    // 电池单体
    NSDictionary *bp = [CCEstimator batteryPack:data];
    if (bp) {
        UZBatteryCellInfo *c = [UZBatteryCellInfo new];
        c.maxVoltage = [bp[@"max"] doubleValue];
        c.minVoltage = [bp[@"min"] doubleValue];
        c.outlierIndex = [bp[@"outlierIndex"] integerValue];
        c.outlierDeltaMv = (NSInteger)lround([bp[@"outlierDeltaMv"] doubleValue]);
        c.outlierCount = [bp[@"outlierCount"] integerValue];
        c.consistencyScore = [bp[@"score"] integerValue];
        c.packDeltaMv = [bp[@"deltaMv"] doubleValue];
        c.stdDevMv = [bp[@"sdMv"] doubleValue];
        c.allMaxVoltage = [bp[@"allMax"] doubleValue];
        c.allMinVoltage = [bp[@"allMin"] doubleValue];
        c.allDeltaMv = [bp[@"allDeltaMv"] doubleValue];
        c.allMaxIndex = [bp[@"allMaxIndex"] integerValue];
        c.allMinIndex = [bp[@"allMinIndex"] integerValue];
        c.cellCount = [bp[@"count"] integerValue];
        c.packVoltage = N(data[@"totalVoltage"], 0);
        c.temperatureRange = [NSString stringWithFormat:@"%@–%@ °C",
                              @((NSInteger)N(data[@"minTemperatureValue"], 0)),
                              @((NSInteger)N(data[@"maxTemperatureValue"], 0))];
        c.outlierText = S(bp[@"outlierText"], @"");
        m.cellInfo = c;
    }

    // 单体电压：真实数据在 nevChargeSystemVoltageDtoList[].batteryVoltage，按子包顺序拼平
    NSMutableArray<NSNumber *> *cells = [NSMutableArray array];
    id groups = data[@"nevChargeSystemVoltageDtoList"];
    if ([groups isKindOfClass:NSArray.class]) {
        for (NSDictionary *g in groups) {
            id arr = g[@"batteryVoltage"];
            if ([arr isKindOfClass:NSArray.class]) [cells addObjectsFromArray:arr];
        }
    }
    if (cells.count) m.cells = cells;

    // 温度探针：probeTemperatures，前 N 个是真实探针，其余上报 215 哨兵值
    id tgroups = data[@"nevChargeSystemTemperatureDtoList"];
    NSDictionary *tg = [tgroups isKindOfClass:NSArray.class] ? [tgroups firstObject] : nil;
    if ([tg isKindOfClass:NSDictionary.class]) {
        id arr = tg[@"probeTemperatures"];
        if ([arr isKindOfClass:NSArray.class]) m.probes = arr;
        m.probeDeclared = (NSInteger)N(tg[@"chargeTemperatureProbeNum"], 0);
    }

    // 充电
    NSDictionary *ch = [CCEstimator charging:data];
    if (ch) {
        m.chargingOn = [ch[@"charging"] boolValue];
        m.chargeGun = S(ch[@"gun"], @"—");
        m.chargeGunType = S(ch[@"gunType"], @"unknown");
        m.chargeGunTypeText = S(ch[@"gunTypeText"], @"类型未上报");
        m.chargeGunHint = S(ch[@"gunAssist"], @"");
        m.chargeAcIn = [ch[@"acIn"] boolValue];
        m.chargeDcIn = [ch[@"dcIn"] boolValue];
        m.chargeAcCode = [ch[@"acCode"] integerValue];
        m.chargeDcCode = [ch[@"dcCode"] integerValue];
        m.chargeGunIn = [ch[@"gunIn"] boolValue];
        m.chargePowerKw = [ch[@"powerKw"] doubleValue];
        m.chargePowerCarKw = [ch[@"powerCarKw"] doubleValue];
        m.chargeStaleKw = [ch[@"staleKw"] doubleValue];
        m.chargeMaxKw = [ch[@"powerMaxKw"] doubleValue];
        m.chargeVolt = [ch[@"volt"] doubleValue];
        m.chargeAmp = [ch[@"amp"] doubleValue];
        m.chargeAcVolt = [ch[@"acVolt"] doubleValue];
        m.chargeLimitA = [ch[@"limit"] doubleValue];
        m.chargeMinutes = [ch[@"mins"] integerValue];
        m.chargeLock = S(ch[@"lock"], @"—");
    }

    // 车身
    m.speedKmh = N(data[@"speed"], 0);
    m.gear = (NSInteger)N(data[@"shiftPosition"], 0);
    m.parkingBrake = N(data[@"electronichandbrakeStatus"], 0) != 0 ? @"拉起" : @"松开";
    m.engineState = [NSString stringWithFormat:@"%@ / %.0f°C",
                     N(data[@"engineStatus"], 0) != 0 ? @"运转" : @"熄火",
                     N(data[@"engineWaterTemp"], 0)];
    m.cabinTemp = N(data[@"vehicleTemperature"], 0);
    m.outsideTemp = N(data[@"environmentalTemp"], 0);
    m.acSetTemp = N(data[@"airConditioningSetTemperature"], 0);

    // 胎压
    NSDictionary *tr = [CCEstimator tires:data];
    NSDictionary *wh = tr[@"wheels"];
    // 旧原生整型模型也使用原始 kPa；网页直接桥接可空 pressure，避免缺失变 0。
    m.tpFrontLeft  = (NSInteger)lround([wh[@"lf"][@"pressure"] doubleValue]);
    m.tpFrontRight = (NSInteger)lround([wh[@"rf"][@"pressure"] doubleValue]);
    m.tpRearLeft   = (NSInteger)lround([wh[@"lr"][@"pressure"] doubleValue]);
    m.tpRearRight  = (NSInteger)lround([wh[@"rr"][@"pressure"] doubleValue]);
    m.tireVerdict = S(tr[@"verdict"], @"—");

    // 保养 / 通信
    NSDictionary *mt = [CCEstimator maintenance:data];
    m.odometerKm = (NSInteger)lround([mt[@"odo"] doubleValue]);
    m.nextServiceKm = (NSInteger)lround([mt[@"next"] doubleValue]);
    m.serviceLeftKm = (NSInteger)lround([mt[@"left"] doubleValue]);
    m.serviceLeftDays = (NSInteger)lround([mt[@"days"] doubleValue]);

    m.satelliteCount = (NSInteger)N(data[@"satNum"], 0);
    m.signalDbm = (NSInteger)N(data[@"signaIntensity"], 0);

    // 12V
    NSDictionary *aux = [CCEstimator auxBattery:data];
    m.auxVoltage = [aux[@"voltage"] doubleValue];
    m.auxVoltage20 = [aux[@"voltage20"] doubleValue];
    m.auxVerdict = S(aux[@"verdict"], @"—");
    return m;
}

@end
