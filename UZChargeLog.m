#import "UZChargeLog.h"
#import "UZVehicleStatus.h"

static NSString *const kChargeLogSuite = @"group.com.dream.carddeck";
static NSString *const kChargeLogKey = @"cd-charge-log-v1";
static const NSInteger kChargeLogMax = 2000;
static const NSTimeInterval kChargeLogKeepDays = 45;
static const NSTimeInterval kChargeLogMinGap = 55;   // 一分钟内没变化就不重复记

@implementation UZChargeLog

+ (NSUserDefaults *)defaults {
    return [[NSUserDefaults alloc] initWithSuiteName:kChargeLogSuite];
}

+ (NSMutableArray *)readAll {
    NSUserDefaults *ud = [self defaults];
    NSString *json = [ud stringForKey:kChargeLogKey];
    if (!json.length) return [NSMutableArray array];
    NSData *d = [json dataUsingEncoding:NSUTF8StringEncoding];
    id obj = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
    if (![obj isKindOfClass:NSArray.class]) return [NSMutableArray array];
    return [obj mutableCopy];
}

+ (void)writeAll:(NSArray *)arr {
    NSData *d = [NSJSONSerialization dataWithJSONObject:arr options:0 error:NULL];
    if (!d) return;
    NSString *json = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    NSUserDefaults *ud = [self defaults];
    [ud setObject:json forKey:kChargeLogKey];
    [ud synchronize];
}

+ (NSString *)str:(id)v {
    if ([v isKindOfClass:NSString.class]) return (NSString *)v;
    if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v stringValue];
    return @"";
}

+ (void)recordWithData:(NSDictionary *)data status:(UZVehicleStatus *)st {
    if (!st) return;
    NSInteger soc = (NSInteger)llround(st.soc);
    if (soc <= 0 || soc > 100) return;

    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    BOOL charging = st.chargingOn;
    double power = st.chargePowerKw;
    if (!isfinite(power) || power < 0) power = 0;

    NSMutableArray *arr = [self readAll];

    // 丢掉过期条目
    NSTimeInterval cutoff = now - kChargeLogKeepDays * 86400.0;
    NSMutableArray *keep = [NSMutableArray arrayWithCapacity:arr.count];
    for (NSDictionary *e in arr) {
        if (![e isKindOfClass:NSDictionary.class]) continue;
        NSTimeInterval t = [e[@"t"] doubleValue] / 1000.0;
        if (t >= cutoff) [keep addObject:e];
    }

    NSDictionary *last = keep.lastObject;
    if (last) {
        NSTimeInterval lt = [last[@"t"] doubleValue] / 1000.0;
        NSInteger lsoc = [last[@"soc"] integerValue];
        BOOL lchg = [last[@"c"] boolValue];
        double lp = [last[@"p"] doubleValue];
        BOOL same = (now - lt < kChargeLogMinGap) && lsoc == soc && lchg == charging && fabs(lp - power) < 0.05;
        if (same) return;   // 充电时 15 秒一刷，没必要每条都存
    }

    NSMutableDictionary *e = [NSMutableDictionary dictionaryWithCapacity:8];
    e[@"t"] = @((long long)(now * 1000.0));
    e[@"soc"] = @(soc);
    e[@"c"] = @(charging ? 1 : 0);
    e[@"p"] = @(round(power * 10) / 10.0);
    double mx = 0;
    id rawMx = data[@"dcacMaxPower"];
    if ([rawMx respondsToSelector:@selector(doubleValue)]) mx = [rawMx doubleValue];
    if (mx > 0.3 && mx < 60) e[@"mx"] = @(round(mx * 10) / 10.0);
    NSString *cs = [self str:data[@"chargeStarttime"]];
    NSString *ce = [self str:data[@"chargeStoptime"]];
    if (cs.length && ![cs hasPrefix:@"2001"] && ![cs hasPrefix:@"2000"]) e[@"cs"] = cs;
    if (ce.length && ![ce hasPrefix:@"2001"] && ![ce hasPrefix:@"2000"]) e[@"ce"] = ce;
    id dm = data[@"chargDeltMins"];
    if ([dm respondsToSelector:@selector(integerValue)]) {
        NSInteger mins = [dm integerValue];
        if (mins > 0 && mins < 60 * 24 * 3) e[@"dm"] = @(mins);
    }
    [keep addObject:e];
    if (keep.count > kChargeLogMax) {
        [keep removeObjectsInRange:NSMakeRange(0, keep.count - kChargeLogMax)];
    }
    [self writeAll:keep];
}

+ (NSArray<NSDictionary *> *)entries {
    return [self readAll];
}

+ (void)clear {
    [[self defaults] removeObjectForKey:kChargeLogKey];
}

@end
