#import "UZFieldMap.h"

static NSString *const kStore = @"cc_field_map";

@implementation UZFieldMap

+ (instancetype)shared {
    static UZFieldMap *m; static dispatch_once_t once;
    dispatch_once(&once, ^{ m = [UZFieldMap new]; });
    return m;
}

- (NSMutableDictionary *)all {
    NSDictionary *d = [NSUserDefaults.standardUserDefaults dictionaryForKey:kStore];
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    if (!d) {
        // 一等公民：锁车状态与档位，先给一套能用的默认值，用户可随意改
        [out setObject:@{@"0": @"已锁", @"1": @"未锁"} forKey:@"driverDoorLock"];
        [out setObject:@{@"1": @"P", @"2": @"R", @"3": @"N", @"4": @"D", @"5": @"S", @"7": @"P"}
                forKey:@"shiftPosition"];
        [self save:out];
        return out;
    }
    for (NSString *k in d) out[k] = [d[k] mutableCopy];
    return out;
}

- (void)save:(NSDictionary *)dict {
    [NSUserDefaults.standardUserDefaults setObject:dict forKey:kStore];
}

- (NSDictionary<NSString *, NSString *> *)mapFor:(NSString *)field {
    id v = [self all][field];
    return [v isKindOfClass:NSDictionary.class] ? v : @{};
}

- (NSString *)labelFor:(NSString *)field raw:(id)raw fallback:(NSString *)fallback {
    if (!field.length || raw == nil || raw == [NSNull null]) return fallback;
    NSString *key = [raw isKindOfClass:NSString.class] ? raw
                  : [raw respondsToSelector:@selector(stringValue)] ? [raw stringValue]
                  : [raw description];
    // 数字统一成整数字符串，避免 7.0 / 7 对不上
    if ([raw isKindOfClass:NSNumber.class]) {
        double d = [raw doubleValue];
        if (d == (double)(long long)d) key = [NSString stringWithFormat:@"%lld", (long long)d];
    }
    NSString *v = [self mapFor:field][key];
    return v.length ? v : fallback;
}

- (void)setLabel:(NSString *)label forField:(NSString *)field value:(NSString *)value {
    if (!field.length || !value.length || !label.length) return;
    NSMutableDictionary *all = [self all];
    NSMutableDictionary *f = [all[field] mutableCopy] ?: [NSMutableDictionary dictionary];
    f[value] = label;
    all[field] = f;
    [self save:all];
}

- (void)removeField:(NSString *)field value:(NSString *)value {
    NSMutableDictionary *all = [self all];
    NSMutableDictionary *f = [all[field] mutableCopy];
    if (!f) return;
    [f removeObjectForKey:value];
    if (f.count) all[field] = f; else [all removeObjectForKey:field];
    [self save:all];
}

- (void)resetField:(NSString *)field {
    NSMutableDictionary *all = [self all];
    [all removeObjectForKey:field];
    [self save:all];
}

- (NSArray<NSString *> *)fields {
    return [[self all].allKeys sortedArrayUsingSelector:@selector(compare:)];
}

+ (NSArray<NSArray<NSString *> *> *)suggestedFields {
    return @[@[@"driverDoorLock", @"车门锁（0/1）"],
             @[@"shiftPosition", @"档位（1..7）"],
             @[@"engineStatus", @"发动机（0/1）"],
             @[@"electronichandbrakeStatus", @"电子手刹（0/1）"],
             @[@"trunk", @"后备厢（0/1）"],
             @[@"sunroof", @"天窗（0/1）"],
             @[@"lowBeam", @"近光灯（0/1）"],
             @[@"airStatus", @"空调（0/1）"]];
}

@end
