#import "CCLog.h"

static NSString *const kKey = @"cc_logbook";
static NSString *const kElec = @"cc_elec_price";
static NSString *const kFuel = @"cc_fuel_price";

@implementation CCLog

+ (NSMutableArray *)readAll {
    NSString *json = [NSUserDefaults.standardUserDefaults stringForKey:kKey];
    if (!json.length) return [NSMutableArray array];
    id arr = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding]
                                             options:0 error:NULL];
    return [arr isKindOfClass:[NSArray class]] ? [arr mutableCopy] : [NSMutableArray array];
}

+ (void)writeAll:(NSArray *)arr {
    NSData *d = [NSJSONSerialization dataWithJSONObject:arr options:0 error:NULL];
    if (d) [NSUserDefaults.standardUserDefaults setObject:[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]
                                                 forKey:kKey];
}

+ (void)recordSoc:(double)soc oil:(double)oil odo:(double)odo {
    if (soc <= 0 || soc > 100 || odo <= 0) return;
    NSMutableArray *all = [self readAll];
    NSDictionary *last = all.lastObject;
    double now = [[NSDate date] timeIntervalSince1970];

    if (last) {
        double dt = now - [last[@"t"] doubleValue];
        double dkm = odo - [last[@"odo"] doubleValue];
        if (dt < 1800 && fabs(dkm) < 1) {
            // 只是又打开一次：刷新最新一条，不堆记录
            all[all.count - 1] = @{@"t": last[@"t"], @"soc": @(soc),
                                   @"oil": @(oil), @"odo": @(odo)};
            [self writeAll:all];
            return;
        }
    }
    [all addObject:@{@"t": @(now), @"soc": @(soc), @"oil": @(oil), @"odo": @(odo)}];
    while (all.count > 2000) [all removeObjectAtIndex:0];
    [self writeAll:all];
}

+ (NSArray<NSDictionary *> *)records {
    return [[self readAll] reverseObjectEnumerator].allObjects;
}

+ (double)batteryKwh { return 18.4; }

+ (double)elecPrice {
    double v = [NSUserDefaults.standardUserDefaults doubleForKey:kElec];
    return v > 0.05 ? v : 0.6;
}

+ (double)fuelPrice {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    double v = [ud doubleForKey:kFuel];
    if (v > 3 && v < 15) return v;
    double live = [ud doubleForKey:@"cc_oil_price"];
    if (live > 3 && live < 15) return live;
    return 7.5;
}

+ (void)setElecPrice:(double)e fuelPrice:(double)f {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    if (e > 0.05 && e < 3) [ud setDouble:e forKey:kElec];
    if (f > 3 && f < 15) [ud setDouble:f forKey:kFuel];
}

+ (NSDictionary *)summary {
    NSArray *asc = [self readAll];
    double km = 0, kwh = 0, liters = 0;
    NSInteger used = 0;
    for (NSUInteger i = 1; i < asc.count; i++) {
        NSDictionary *a = asc[i - 1], *b = asc[i];
        double dkm = [b[@"odo"] doubleValue] - [a[@"odo"] doubleValue];
        if (dkm < 0.5 || dkm > 1000) continue;      // 没动或异常跳变，不计
        double dsoc = [a[@"soc"] doubleValue] - [b[@"soc"] doubleValue];
        double doil = [a[@"oil"] doubleValue] - [b[@"oil"] doubleValue];
        if (dsoc < 0) dsoc = 0;                      // 中途充过电
        if (doil < 0) doil = 0;                      // 中途加过油
        km += dkm;
        kwh += dsoc / 100.0 * [self batteryKwh];
        liters += doil;
        used++;
    }
    if (km < 1) return @{@"samples": @(asc.count), @"ok": @NO};
    double cost = kwh * [self elecPrice] + liters * [self fuelPrice];
    return @{@"samples": @(asc.count), @"ok": @YES,
             @"km": @(km), @"kwh": @(kwh), @"liters": @(liters),
             @"kwh100": @(kwh / km * 100.0),
             @"l100": @(liters / km * 100.0),
             @"cost": @(cost), @"costPerKm": @(cost / km),
             @"intervals": @(used),
             @"elecPrice": @([self elecPrice]), @"fuelPrice": @([self fuelPrice])};
}

@end
