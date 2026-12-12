#import "CCEstimator.h"
#import <math.h>

static double Num(id v, double dflt) {
    if ([v respondsToSelector:@selector(doubleValue)]) return [v doubleValue];
    return dflt;
}
static NSDate *ParseTime(NSString *s) {
    if (![s isKindOfClass:NSString.class] || s.length < 19) return nil;
    static NSDateFormatter *f = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateFormatter new];
        f.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        f.timeZone = [NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
    });
    return [f dateFromString:[s substringToIndex:19]];
}
static double Clamp(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }

@implementation CCEstimator

#pragma mark - 电池包一致性

+ (NSDictionary *)batteryPack:(NSDictionary *)data {
    NSArray *groups = data[@"nevChargeSystemVoltageDtoList"];
    NSMutableArray *cells = [NSMutableArray array];
    if ([groups isKindOfClass:NSArray.class]) {
        for (NSDictionary *g in groups) {
            if (![g isKindOfClass:NSDictionary.class]) continue;
            NSArray *arr = g[@"batteryVoltage"];
            if ([arr isKindOfClass:NSArray.class]) [cells addObjectsFromArray:arr];
        }
    }
    if (cells.count < 4) return nil;

    // 1) 中位数做基准，避免个别坏点把均值带偏
    NSMutableArray *sorted = [NSMutableArray arrayWithArray:cells];
    [sorted sortUsingComparator:^NSComparisonResult(id a, id b) {
        return [a doubleValue] < [b doubleValue] ? NSOrderedAscending : NSOrderedDescending;
    }];
    double median = Num(sorted[sorted.count / 2], 0);

    // 2) MAD 判离群：偏离中位数超过 max(6×MAD, 20 mV) 的算坏点
    NSMutableArray *devs = [NSMutableArray array];
    for (id c in cells) [devs addObject:@(fabs(Num(c, 0) - median))];
    [devs sortUsingComparator:^NSComparisonResult(id a, id b) {
        return [a doubleValue] < [b doubleValue] ? NSOrderedAscending : NSOrderedDescending;
    }];
    double mad = Num(devs[devs.count / 2], 0);
    double threshold = MAX(6.0 * mad, 0.020);

    NSMutableArray *outliers = [NSMutableArray array];
    NSMutableArray *main = [NSMutableArray array];
    double allMax = -1e9, allMin = 1e9;
    NSInteger allMaxIdx = 0, allMinIdx = 0;
    NSInteger firstOutlierIndex = 0;
    double maxOutlierDev = 0;
    for (NSInteger i = 0; i < cells.count; i++) {
        double v = Num(cells[i], 0);
        if (v > allMax) { allMax = v; allMaxIdx = i + 1; }
        if (v < allMin) { allMin = v; allMinIdx = i + 1; }
        if (fabs(v - median) > threshold) {
            double dev = (v - median) * 1000.0;
            if (!firstOutlierIndex) firstOutlierIndex = i + 1;
            if (fabs(dev) > fabs(maxOutlierDev)) maxOutlierDev = dev;
            [outliers addObject:@{@"index": @(i + 1), @"v": @(v), @"dev": @(dev)}];
        } else {
            [main addObject:@(v)];
        }
    }

    // 3) 主体一致性
    double sum = 0, mx = -1e9, mn = 1e9;
    NSInteger mxIdx = 0, mnIdx = 0;
    for (id c in main) sum += Num(c, 0);
    double avg = main.count ? sum / main.count : median;
    for (NSInteger i = 0; i < main.count; i++) {
        double v = Num(main[i], 0);
        if (v > mx) { mx = v; mxIdx = i; }
        if (v < mn) { mn = v; mnIdx = i; }
    }
    double var = 0;
    for (id c in main) { double d = Num(c, 0) - avg; var += d * d; }
    double sd = main.count ? sqrt(var / main.count) : 0;
    double deltaMv = (mx - mn) * 1000.0;

    // 4) 打分：主体压差为主，每个坏点再扣 10 分
    double score = Clamp(100.0 - deltaMv * 1.4 - sd * 700.0 - outliers.count * 10.0, 0, 100);
    NSString *verdict;
    if (outliers.count) verdict = [NSString stringWithFormat:@"%lu 节离群，建议观察",
                                   (unsigned long)outliers.count];
    else if (deltaMv < 30) verdict = @"很均衡";
    else if (deltaMv < 60) verdict = @"正常";
    else if (deltaMv < 100) verdict = @"偏大，留意";
    else verdict = @"压差过大，建议检测";

    NSString *outlierText = @"无";
    if (outliers.count) {
        NSMutableArray *parts = [NSMutableArray array];
        NSInteger n = MIN((NSInteger)outliers.count, 3);
        for (NSInteger i = 0; i < n; i++) {
            NSDictionary *o = outliers[i];
            [parts addObject:[NSString stringWithFormat:@"第%@节 %.3f V（%.0f mV）",
                              o[@"index"], [o[@"v"] doubleValue], [o[@"dev"] doubleValue]]];
        }
        outlierText = [parts componentsJoinedByString:@"，"];
    }

    return @{@"count": @(cells.count),
             @"mainCount": @(main.count),
             @"avg": @(avg),
             @"median": @(median),
             @"max": @(mx), @"maxIndex": @(mxIdx + 1),
             @"min": @(mn), @"minIndex": @(mnIdx + 1),
             @"allMax": @(allMax), @"allMaxIndex": @(allMaxIdx),
             @"allMin": @(allMin), @"allMinIndex": @(allMinIdx),
             @"allDeltaMv": @((allMax - allMin) * 1000.0),
             @"deltaMv": @(deltaMv),
             @"sdMv": @(sd * 1000.0),
             @"outlierCount": @(outliers.count),
             @"outlierIndex": @(firstOutlierIndex),
             @"outlierDeltaMv": @(maxOutlierDev),
             @"outlierText": outlierText,
             @"score": @(score),
             @"verdict": verdict};
}

#pragma mark - 胎压原始返回值

/// 主显示不作温度折算。cold / avgCold 仅为旧原生页面的兼容键，值同原始压力。
+ (NSDictionary *)tires:(NSDictionary *)data {
    NSArray *keys = @[@"lf", @"rf", @"lr", @"rr"];
    NSArray *names = @[@"左前", @"右前", @"左后", @"右后"];
    NSArray *full = @[@"leftFront", @"rightFront", @"leftRear", @"rightRear"];
    id (^value)(id) = ^id(id v) {
        return [v isKindOfClass:NSNumber.class] && isfinite([v doubleValue]) ? v : nil;
    };
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSMutableDictionary *sensors = [NSMutableDictionary dictionary];
    NSMutableArray *pressures = [NSMutableArray array];
    NSMutableArray *warns = [NSMutableArray array];
    NSMutableArray *codes = [NSMutableArray array];
    BOOL pending = NO;
    for (NSUInteger i = 0; i < keys.count; i++) {
        NSString *k = keys[i];
        id p = value(data[[NSString stringWithFormat:@"%@TyrePressure", k]]);
        id t = value(data[[NSString stringWithFormat:@"%@TireTemperature", full[i]]]);
        id w = value(data[[NSString stringWithFormat:@"%@PressureWarning", k]]);
        NSMutableDictionary *wheel = [@{@"name": names[i]} mutableCopy];
        if (p) { wheel[@"pressure"] = p; wheel[@"hot"] = p; wheel[@"cold"] = p; [pressures addObject:p]; }
        if (t) wheel[@"temp"] = t; // 0 / 负温有效；缺失不造默认温度。
        if (w) wheel[@"warning"] = w;
        if (w && [w doubleValue] != 0) { [warns addObject:names[i]]; pending = YES; }
        [codes addObject:[NSString stringWithFormat:@"%@ %@", names[i], w ?: @"—"]];
        sensors[k] = wheel; // 保留独立胎温/状态；桥接缺失字段转 JSON null。
        if (p) out[k] = wheel; // 旧页遍历 wheels 会将 cold 加入 NSArray，不能放缺失压力轮。
    }
    id ps = value(data[@"tyrePressureStatus"]), ts = value(data[@"tireTemperatureStatus"]);
    pending |= (ps && [ps doubleValue] != 0) || (ts && [ts doubleValue] != 0);
    NSString *verdict = [NSString stringWithFormat:@"返回状态：胎压 %@ / 胎温 %@；逐轮 %@%@",
        ps ?: @"—", ts ?: @"—", [codes componentsJoinedByString:@"、"], pending ? @"（待核实）" : @""];
    double sum = 0, spread = 0;
    for (NSNumber *n in pressures) sum += n.doubleValue;
    double avg = pressures.count ? sum / pressures.count : 0;
    for (NSNumber *n in pressures) spread = MAX(spread, fabs(n.doubleValue - avg));
    NSMutableDictionary *result = [@{@"wheels": out, @"sensors": sensors, @"verdict": verdict, @"warnings": warns,
        @"tyrePressureStatus": ps ?: NSNull.null, @"tireTemperatureStatus": ts ?: NSNull.null} mutableCopy];
    if (pressures.count) { result[@"avgCold"] = @(avg); result[@"spread"] = @(spread); }
    return result;
}

#pragma mark - 12V 电瓶

+ (void)recordSample:(NSDictionary *)data {
    NSNumber *v = data[@"batteryVoltage"];
    if (![v isKindOfClass:NSNumber.class] || Num(v, 0) <= 0) return;
    NSMutableArray *hist = [[[NSUserDefaults standardUserDefaults] arrayForKey:@"cc_v12_hist"] mutableCopy];
    if (!hist) hist = [NSMutableArray array];
    [hist addObject:@{@"t": @([[NSDate date] timeIntervalSince1970]), @"v": v}];
    if (hist.count > 200) [hist removeObjectsInRange:NSMakeRange(0, hist.count - 200)];
    [NSUserDefaults.standardUserDefaults setObject:hist forKey:@"cc_v12_hist"];
}

+ (void)resetHistory {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"cc_v12_hist"];
}

+ (NSDictionary *)auxBattery:(NSDictionary *)data {
    NSNumber *vn = data[@"batteryVoltage"];
    if (![vn isKindOfClass:NSNumber.class] || Num(vn, 0) <= 0) return nil;
    double v = Num(vn, 0);
    double amb = Num(data[@"environmentalTemp"], 20);
    BOOL engineOn = Num(data[@"engineStatus"], 0) != 0;

    // 铅酸开路电压：温度每低 1℃ 约低 12 mV
    double v20 = v + 0.012 * (20.0 - amb);
    double score = Clamp((v20 - 11.85) / (12.75 - 11.85) * 100.0, 0, 100);

    // 历史斜率 → 每天掉多少伏
    NSArray *hist = [[NSUserDefaults standardUserDefaults] arrayForKey:@"cc_v12_hist"];
    double perDay = 0; BOOL hasSlope = NO;
    if (hist.count >= 3) {
        NSDictionary *first = hist.firstObject, *last = hist.lastObject;
        double dt = Num(last[@"t"], 0) - Num(first[@"t"], 0);
        double dv = Num(last[@"v"], 0) - Num(first[@"v"], 0);
        if (dt > 3600 && dv < 0) { perDay = -dv / dt * 86400.0; hasSlope = YES; }
    }
    NSString *daysText;
    if (engineOn) daysText = @"发动机在转，暂不评估";
    else if (hasSlope && perDay > 0.0005) {
        double days = (v20 - 11.60) / perDay;
        daysText = [NSString stringWithFormat:@"约 %.0f 天", Clamp(days, 0, 365)];
    } else {
        daysText = [NSString stringWithFormat:@"样本不足（已记 %lu 笔）", (unsigned long)hist.count];
    }
    NSString *verdict;
    if (v20 >= 12.6) verdict = @"满电";
    else if (v20 >= 12.3) verdict = @"良好";
    else if (v20 >= 12.0) verdict = @"偏低";
    else verdict = @"亏电，尽快补电";

    return @{@"voltage": @(v), @"voltage20": @(v20), @"score": @(score),
             @"verdict": verdict, @"days": daysText, @"samples": @(hist.count)};
}


#pragma mark - 充电

/// 字段名在不同车型/协议版本里有几种写法，按顺序取第一个有值的
static id FirstKey(NSDictionary *d, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        id v = d[k];
        if (!v || v == NSNull.null) continue;
        if ([v isKindOfClass:NSString.class] && [v length] == 0) continue;
        return v;
    }
    return nil;
}

+ (NSDictionary *)charging:(NSDictionary *)data {
    id gunRaw = FirstKey(data, @[@"chargingGunConnectionState", @"acChargeGunConnectionState",
                                 @"dcDhargeGunConnectionState"]);
    double gun = Num(gunRaw, -1);
    double battStatus = Num(FirstKey(data, @[@"batteryChargeStatus"]), -1);
    double chgStatus = Num(FirstKey(data, @[@"chargeStatus"]), -1);

    double kwCar = Num(data[@"dcacRealPower"], 0);         // 车机上报的实时充电功率（kW）
    double kwMax = Num(data[@"dcacMaxPower"], 0);          // kW
    double packV = Num(data[@"totalVoltage"], 0);          // 电池包电压（V）
    double acVolt = Num(data[@"acPowerExternalVal"], 0);   // 市电输入电压（V），不是电池电压
    double amp = Num(data[@"totalCurrent"], 0);            // 车机上报的充电电流（A）
    double limit = Num(data[@"acPowerLimitVal"], 0);       // A（限流）
    double mins = Num(data[@"chargDeltMins"], 0);
    double dcState = Num(data[@"dcStatus"], -1);
    double lock = Num(data[@"acPowerLockStatus"], -1);

    // 功率优先用车机上报值；没有就按电池包电压 × 电流折算，再退到市电电压。
    double kw = kwCar;
    if (kw <= 0.05 && packV > 0 && amp > 0.1) kw = packV * amp / 1000.0;
    if (kw <= 0.05 && acVolt > 0 && amp > 0.1) kw = acVolt * amp / 1000.0;

    // 快充 / 慢充：交流枪与直流枪在车况里是两个独立字段，不能再被 FirstKey 合成一个值。
    // 官方 App 的远程视频、车检都用同一套；值 1/2 都算「枪已接上」，0 是未接，缺失是未上报。
    double ac = Num(data[@"acChargeGunConnectionState"], -1);
    double dc = Num(data[@"dcDhargeGunConnectionState"], -1);
    BOOL acIn = ac == 1 || ac == 2;
    BOOL dcIn = dc == 1 || dc == 2;

    NSString *gunType;
    if (acIn && dcIn) gunType = @"both";        // 双枪同时接上，不是正常状态
    else if (dcIn) gunType = @"dc";
    else if (acIn) gunType = @"ac";
    else if (ac >= 0 || dc >= 0) gunType = @"none";
    else gunType = @"unknown";

    BOOL gunKnown = gun >= 0 || ac >= 0 || dc >= 0;
    BOOL gunIn = (ac >= 0 || dc >= 0) ? (acIn || dcIn) : (gun == 1 || gun == 2);
    // 没插枪就不算充电：车机经常把上一次充电的功率/电流留在字段里，
    // 旧逻辑只看 kw > 0 就会出现「未插枪 · 充电中 0.8 kW」这种自相矛盾的画面。
    // batteryChargeStatus：1 才是充电中；2 视为已充满/未通电，不再当充电。
    // 枪状态缺失时才退回到功率判断，并且排除 chargeStatus=3（结束/未充）这种残留。
    BOOL charging;
    if (gunKnown) charging = gunIn && (kw > 0.05 || battStatus == 1);
    else charging = battStatus == 1 || (battStatus < 0 && kw > 0.3 && chgStatus != 3);

    // 未插枪时的残留功率留个凭证，界面可以写明「已忽略」。
    double staleKw = 0;
    if (gunKnown && !gunIn) {
        staleKw = kw;
        kw = 0;
        amp = 0;
        mins = 0;
    }
    BOOL conflict = gunKnown && !gunIn && (battStatus == 1);

    NSString *gunText;
    if (gun < 0) gunText = @"—";
    else if (gun == 0) gunText = @"未插枪";
    else if (gun == 1) gunText = @"已插枪";
    else if (gun == 2) gunText = @"已插枪（已锁）";
    else gunText = [NSString stringWithFormat:@"未知（%.0f）", gun];

    // 类型文案按交流/直流字段走，比 0/1/2 这种裸状态码好读。
    NSString *gunTypeText;
    if ([gunType isEqualToString:@"ac"]) gunTypeText = @"慢充枪 · 交流";
    else if ([gunType isEqualToString:@"dc"]) gunTypeText = @"快充枪 · 直流";
    else if ([gunType isEqualToString:@"both"]) gunTypeText = @"双枪同时连接";
    else if ([gunType isEqualToString:@"none"]) gunTypeText = @"未插枪";
    else gunTypeText = @"类型未上报";

    // 功率反证：交流慢充上限一般 7 kW 以内，超过还判成慢充就是字段口径不对，标出来不下结论。
    NSString *gunAssist = @"";
    if ([gunType isEqualToString:@"ac"] && kw >= 7.0) {
        gunAssist = [NSString stringWithFormat:@"功率 %.1f kW 超出交流慢充常见上限，类型待核", kw];
    } else if ([gunType isEqualToString:@"both"]) {
        gunAssist = @"交流与直流都报已连接，检查后只保留一路";
    } else if ([gunType isEqualToString:@"unknown"] && gunIn) {
        gunAssist = @"车机没报交流/直流，只能确认枪已接";
    }

    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"gun"] = gunText;
    out[@"gunType"] = gunType;
    out[@"gunTypeText"] = gunTypeText;
    out[@"gunAssist"] = gunAssist;
    out[@"acIn"] = @(acIn);
    out[@"dcIn"] = @(dcIn);
    out[@"acCode"] = @(ac);
    out[@"dcCode"] = @(dc);
    out[@"gunKnown"] = @(gunKnown);
    out[@"gunIn"] = @(gunIn);
    out[@"charging"] = @(charging);
    out[@"powerKw"] = @(kw);
    out[@"powerCarKw"] = @(kwCar);
    out[@"staleKw"] = @(staleKw);
    out[@"conflict"] = @(conflict);
    out[@"powerMaxKw"] = @(kwMax);
    // voltage 一律给电池包电压；市电输入单独放 acVolt，避免把 195 V 当成充电电压。
    out[@"volt"] = @(packV > 0 ? packV : acVolt);
    out[@"acVolt"] = @(acVolt);
    out[@"amp"] = @(amp);
    out[@"limit"] = @(limit);
    out[@"mins"] = @(mins);
    out[@"battStatus"] = @(battStatus);
    out[@"chgStatus"] = @(chgStatus);
    out[@"dcState"] = @(dcState);
    out[@"lock"] = lock < 0 ? @"—" : (lock == 0 ? @"未锁" : @"已锁");
    out[@"hasAny"] = @(gunKnown || battStatus >= 0 || kwMax > 0 || acVolt > 0);
    return out;
}

#pragma mark - 续航与成本

+ (NSDictionary *)range:(NSDictionary *)data {
    double oilMile = Num(data[@"remainedOilMile"], 0);
    double pwrMile = Num(data[@"remainedPowerMile"], 0);
    double soc = Num(data[@"socDsp"], Num(data[@"soc"], 0));
    double fuelPct = Num(data[@"remainingFuel"], -1);
    double fuel = (fuelPct >= 0 && fuelPct <= 100) ? fuelPct / 100.0 * 51.0 : 0; // UNI-Z 油箱 51 L
    if (oilMile <= 0 && pwrMile <= 0) return nil;

    double total = oilMile + pwrMile;
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"oilMile"] = @(oilMile);
    out[@"powerMile"] = @(pwrMile);
    out[@"totalMile"] = @(total);
    out[@"fuelL"] = @(fuel);
    out[@"soc"] = @(soc);

    // 用剩余油量反推百公里油耗：能自洽就说明单位没猜错
    if (oilMile > 20 && fuel > 0.5) {
        double l100 = fuel * 100.0 / oilMile;
        out[@"estL100"] = @(l100);
        out[@"unitCheck"] = (l100 > 3 && l100 < 15) ? @"自洽" : @"存疑";
    }
    // 成本：油价 7.5 元/L，电价 0.6 元/kWh，电池 18.4 kWh
    double oilCost = fuel * 7.5;
    double kwh = 18.4 * soc / 100.0;
    out[@"costOil"] = @(oilCost);
    out[@"costPower"] = @(kwh * 0.6);
    out[@"kwhLeft"] = @(kwh);
    return out;
}

#pragma mark - 保养

+ (NSDictionary *)maintenance:(NSDictionary *)data {
    double odo = Num(data[@"totalOdometer"], 0);
    if (odo <= 0) return nil;
    double cycle = 5000;
    double next = ceil(odo / cycle) * cycle;
    if (next <= odo) next += cycle;
    double left = next - odo;
    // 按每天 40 km 粗估天数
    double days = left / 40.0;
    return @{@"odo": @(odo), @"next": @(next), @"left": @(left),
             @"days": @(days), @"cycle": @(cycle)};
}

#pragma mark - 新鲜度

+ (NSInteger)freshnessSeconds:(NSDictionary *)data {
    NSDate *gps = ParseTime(data[@"gpsTime"]);
    if (!gps) gps = ParseTime(data[@"deviceTime"]);
    if (!gps) return -1;
    return (NSInteger)[[NSDate date] timeIntervalSinceDate:gps];
}

#pragma mark - 电池 SOH

/// 磷酸铁锂 OCV 近似表（%SOC → V），用于判断同样 SOC 下电压平台是否整体下滑
static double LFPOcv(double soc) {
    static const double tbl[11] = {3.000, 3.225, 3.262, 3.283, 3.296, 3.305, 3.313, 3.322, 3.331, 3.352, 3.450};
    soc = Clamp(soc, 0, 100);
    double x = soc / 10.0;
    int i = (int)floor(x);
    if (i >= 10) return tbl[10];
    double f = x - i;
    return tbl[i] * (1 - f) + tbl[i + 1] * f;
}

+ (NSDictionary *)batterySOH:(NSDictionary *)data {
    NSDictionary *bp = [self batteryPack:data];
    double soc = Num(data[@"socDsp"], Num(data[@"soc"], 0));
    if (!bp || soc <= 0) return nil;

    double avg = [bp[@"avg"] doubleValue];
    double delta = [bp[@"deltaMv"] doubleValue];
    double sd = [bp[@"sdMv"] doubleValue];
    NSInteger outliers = [bp[@"outlierCount"] integerValue];

    // 1) 电压平台偏差：同样 SOC 下，实测平均单体电压比新电池低多少
    double expect = LFPOcv(soc);
    double platformMv = (avg - expect) * 1000.0;

    // 2) 一致性损耗：压差与标准差超出健康区间的部分
    double consistPenalty = MAX(0, delta - 20) * 0.25 + MAX(0, sd - 4) * 1.2;

    // 3) 离群单体
    double outPenalty = outliers * 2.5;

    // 4) 平台下滑（-40 mV 以内视为正常老化范围）
    double platPenalty = platformMv < -15 ? MIN(12.0, (-platformMv - 15) * 0.25) : 0;

    double soh = Clamp(100.0 - consistPenalty - outPenalty - platPenalty, 60, 100);

    // 置信度：充电中和中段 SOC 的样本更可信；chargeStatus=3 是“结束/未充”，
    // 不能只按非零判断，否则会把停车状态误标成充电中。
    NSDictionary *chg = [self charging:data];
    BOOL charging = [chg[@"charging"] boolValue];
    NSString *conf;
    if (soc > 15 && soc < 95 && outliers <= 2) conf = charging ? @"高（充电中）" : @"中";
    else conf = @"低（SOC 极值或离群偏多）";

    NSMutableArray *basis = [NSMutableArray array];
    [basis addObject:[NSString stringWithFormat:@"压差 %.0f mV → −%.1f", delta, MAX(0, delta - 20) * 0.25]];
    [basis addObject:[NSString stringWithFormat:@"标准差 %.1f mV → −%.1f", sd, MAX(0, sd - 4) * 1.2]];
    if (outliers) [basis addObject:[NSString stringWithFormat:@"离群 %ld 节 → −%.1f", (long)outliers, outliers * 2.5]];
    [basis addObject:[NSString stringWithFormat:@"平台 %.0f mV（期望 %.3f V）→ −%.1f", platformMv, expect, platPenalty]];

    return @{@"soh": @(soh), @"confidence": conf,
             @"platformMv": @(platformMv), @"expect": @(expect),
             @"basis": [basis componentsJoinedByString:@"；"]};
}

#pragma mark - 油量多源估算

+ (NSDictionary *)fuel:(NSDictionary *)data {
    // fuelLeftover 实测不是升：127.0 与 50% 对不上，偶尔还会变成 22.0。
    // 稳定口径用 remainingFuel 百分比 × UNI-Z 51 L 油箱。
    double raw = Num(data[@"fuelLeftover"], 0);
    double mile = Num(data[@"remainedOilMile"], 0);
    double pct = Num(data[@"remainingFuel"], -1);
    double consRaw = Num(data[@"fuelConsumption100km"], 0);
    const double tank = 51.0;           // UNI-Z 插混油箱

    if (pct < 0 || pct > 100) return nil;
    double liters = pct / 100.0 * tank;

    // 用于反推续航的油耗：优先车机表显；表显为 0 时用「油量/油续航」反推。
    double c = (consRaw > 2 && consRaw < 20) ? consRaw : 0;
    if (c <= 0 && liters > 0 && mile > 20) c = liters * 100.0 / mile;
    if (c <= 0) c = 8.6;

    NSString *conf = consRaw > 2 && consRaw < 20 ? @"车机表显" : @"百分比折算 + 续航反推";
    double range = mile > 0 ? mile : (liters / c * 100.0);

    return @{@"liters": @(liters), @"lo": @(liters), @"hi": @(liters),
             @"cons": @(consRaw), @"consUsed": @(c), @"range": @(range),
             @"confidence": conf,
             @"sources": @"remainingFuel × 51 L",
             @"pct": @(pct), @"compare": @"", @"pair": @[],
             @"rawFuelLeftover": @(raw)};
}

#pragma mark - 出行成本

+ (NSDictionary *)cost:(NSDictionary *)data oilPrice:(double)oilPrice powerPrice:(double)powerPrice {
    NSDictionary *f = [self fuel:data];
    if (!f) return nil;

    double liters = [f[@"liters"] doubleValue];
    double cons = [f[@"consUsed"] doubleValue];
    double soc = Num(data[@"socDsp"], 0);
    double kwh = 18.4 * soc / 100.0;

    // 每公里：插混按 7 成用电、3 成用油的混合口径
    // CLTC 电耗参考：18.4 kWh / 125 km = 14.72 kWh/100km；不要把 18.4 当成百公里电耗。
    double perKmOil = oilPrice * cons / 100.0;
    double perKmPower = powerPrice * (18.4 / 125.0 * 100.0) / 100.0;
    double perKm = perKmOil * 0.3 + perKmPower * 0.7;

    double remainCost = liters * oilPrice + kwh * powerPrice;
    double daily = perKm * 40.0;                       // 每天 40 km

    return @{@"oilPrice": @(oilPrice), @"powerPrice": @(powerPrice),
             @"perKm": @(perKm), @"perKmOil": @(perKmOil), @"perKmPower": @(perKmPower),
             @"remainCost": @(remainCost), @"daily": @(daily), @"monthly": @(daily * 30),
             @"kwhLeft": @(kwh), @"liters": @(liters)};
}

#pragma mark - 车辆体检

/// 官方「车辆检测」的 17 项，口径与引力域一致：看的是 car/data 里同名键，0 正常、非 0 故障。
/// 全部本地判定，不调 dg/app/api/check/result-with-insert（那条会往服务端插一条检测记录）。
+ (NSDictionary *)checkup:(NSDictionary *)data {
    if (![data isKindOfClass:NSDictionary.class] || data.count == 0) return nil;

    // group / 字段名 / 显示名 / 故障时的解释
    NSArray *defs = @[
        @[@"电器", @"lcdarStatus", @"右并线辅助", @"右侧并线辅助系统报故障"],
        @[@"电器", @"lcdalStatus", @"左并线辅助", @"左侧并线辅助系统报故障"],
        @[@"电器", @"reverseRadarStatus", @"倒车雷达", @"倒车雷达系统报故障"],
        @[@"电器", @"airbagSystemStatus", @"安全气囊", @"安全气囊系统报故障"],
        @[@"电器", @"tyrePressureStatus", @"胎压", @"胎压监测报故障"],
        @[@"电器", @"tireTemperatureStatus", @"胎温", @"胎温异常"],
        @[@"电器", @"machineOilStatus", @"机油", @"机油不足或压力异常"],
        @[@"底盘", @"assistantSteeringStatus", @"助力转向", @"EPS 报故障"],
        @[@"底盘", @"vehicleStabilityControlSystemStatus", @"车身稳定", @"ESP 报故障"],
        @[@"底盘", @"absStatus", @"ABS", @"防抱死系统报故障"],
        @[@"底盘", @"brakeFluidStatus", @"制动液", @"制动液液位低"],
        @[@"底盘", @"lfPressureWarning", @"左前胎压", @"左前轮胎压告警"],
        @[@"底盘", @"rfPressureWarning", @"右前胎压", @"右前轮胎压告警"],
        @[@"底盘", @"lrPressureWarning", @"左后胎压", @"左后轮胎压告警"],
        @[@"底盘", @"rrPressureWarning", @"右后胎压", @"右后轮胎压告警"],
        @[@"动力", @"engineSystemStatus", @"发动机", @"发动机管理系统报故障"],
        @[@"动力", @"transmissionSystemStatus", @"变速箱", @"变速箱控制系统报故障"],
    ];

    NSMutableArray *items = [NSMutableArray array];
    NSMutableArray *badNames = [NSMutableArray array];
    NSInteger ok = 0, bad = 0, unknown = 0;

    for (NSArray *def in defs) {
        id raw = data[def[1]];
        NSString *status;
        id value = @"—";
        if (raw == nil || raw == NSNull.null) {
            status = @"unknown";
            unknown++;
        } else {
            double v = Num(raw, 0);
            value = @(v);
            // 这几项都是「布尔告警位」，只有 0 和非 0 两种含义
            status = (v == 0) ? @"ok" : @"bad";
            if (v == 0) ok++;
            else { bad++; [badNames addObject:def[2]]; }
        }
        [items addObject:@{@"group": def[0], @"code": def[1], @"name": def[2],
                           @"hint": def[3], @"value": value, @"status": status}];
    }

    NSString *summary;
    if (bad > 0) {
        summary = [NSString stringWithFormat:@"%ld 项异常：%@", (long)bad,
                   [badNames componentsJoinedByString:@"、"]];
    } else if (unknown > 0) {
        summary = [NSString stringWithFormat:@"%ld 项正常 · %ld 项无数据", (long)ok, (long)unknown];
    } else {
        summary = [NSString stringWithFormat:@"%ld 项全部正常", (long)ok];
    }

    return @{@"items": items, @"total": @(ok + bad + unknown),
             @"ok": @(ok), @"bad": @(bad), @"unknown": @(unknown),
             @"summary": summary,
             @"time": ([data[@"lastUpdatedTime"] isKindOfClass:NSString.class] ? data[@"lastUpdatedTime"] : @""),
             @"stale": @([self freshnessSeconds:data])};
}

@end
