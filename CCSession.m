#import "CCSession.h"
#import <Security/Security.h>

NSString *const CCSessionDidChangeNotification = @"CCSessionDidChangeNotification";

// 与 CCAPI 共用同一套钥匙串账号/共享域，但本文件自己读，不调用 CCAPI（CCAPI 反过来读本类）。
static NSString *const kSvc = @"com.local.carstatus";
static NSString *const kSharedGroup = @"group.com.dream.carddeck";

static NSString *const kKeyAccess = @"access";
static NSString *const kKeyRefresh = @"refresh";
static NSString *const kKeyCar = @"carId";
static NSString *const kKeyName = @"userName";
static NSString *const kKeyAvatar = @"userAvatar";
static NSString *const kKeyModel = @"model";
static NSString *const kKeyPlate = @"licensePlate";
static NSString *const kKeyPinSet = @"pinSet";
static NSString *const kKeyExpiry = @"expiry";
static NSString *const kKeyGeneration = @"generation";

static NSString *const kMirrorExpiry = @"cc_expiry";
static NSString *const kLegacyAccess = @"cc_token";
static NSString *const kLegacyRefresh = @"cc_refresh";
static NSString *const kLegacyCar = @"cc_car";

static NSUInteger CCSessionGenerationCache = 0;
static BOOL CCSessionGenerationLoaded = NO;

#pragma mark - 共享域 / 钥匙串（本地实现，避免依赖 CCAPI）

static NSUserDefaults *CCSessionSharedDefaults(void) {
    static NSUserDefaults *ud = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ud = [[NSUserDefaults alloc] initWithSuiteName:kSharedGroup];
        if (!ud) ud = NSUserDefaults.standardUserDefaults;
    });
    return ud;
}

/// 读镜像字符串：共享域优先，其次标准域（读到就回填共享域）。
static NSString *CCSessionMirror(NSString *key) {
    NSString *v = [CCSessionSharedDefaults() stringForKey:key];
    if (!v.length) {
        v = [[NSUserDefaults standardUserDefaults] stringForKey:key];
        if (v.length) [CCSessionSharedDefaults() setObject:v forKey:key];
    }
    return v.length ? v : nil;
}

static void CCSessionSetMirror(NSString *key, NSString *value) {
    if (value.length) {
        [CCSessionSharedDefaults() setObject:value forKey:key];
        [[NSUserDefaults standardUserDefaults] setObject:value forKey:key];
    } else {
        [CCSessionSharedDefaults() removeObjectForKey:key];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:key];
    }
}

static NSString *CCSessionKCString(NSString *account) {
    NSDictionary *q = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                        (__bridge id)kSecAttrService: kSvc,
                        (__bridge id)kSecAttrAccount: account,
                        (__bridge id)kSecReturnData: @YES,
                        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne};
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &out) != errSecSuccess) return nil;
    NSData *data = (__bridge_transfer NSData *)out;
    if (!data.length) return nil;
    NSString *s = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return s.length ? s : nil;
}

static void CCSessionKCSet(NSString *account, NSString *value) {
    NSDictionary *base = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                           (__bridge id)kSecAttrService: kSvc,
                           (__bridge id)kSecAttrAccount: account};
    SecItemDelete((__bridge CFDictionaryRef)base);
    if (!value.length) return;
    NSMutableDictionary *add = [base mutableCopy];
    add[(__bridge id)kSecValueData] = [value dataUsingEncoding:NSUTF8StringEncoding];
    add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    SecItemAdd((__bridge CFDictionaryRef)add, NULL);
}

/// 镜像读：钥匙串优先，然后旧键 / 共享域 / 标准域。
static NSString *CCSessionMirrorRead(NSString *account, NSArray<NSString *> *legacyKeys) {
    NSString *v = CCSessionKCString(account);
    if (v.length) return v;
    for (NSString *k in legacyKeys) {
        v = CCSessionMirror(k);
        if (v.length) return v;
    }
    return nil;
}

static NSString *CCString(id v) {
    if ([v isKindOfClass:NSString.class]) return (NSString *)v;
    if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v stringValue];
    return @"";
}

static NSString *CCISOFromInterval(double t) {
    if (!(t > 0)) return @"";
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.timeZone = [NSTimeZone timeZoneWithAbbreviation:@"UTC"];
    f.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss'Z'";
    return [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:t]] ?: @"";
}

static double CCIntervalFromISO(NSString *iso) {
    if (!iso.length) return 0;
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.timeZone = [NSTimeZone timeZoneWithAbbreviation:@"UTC"];
    f.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss'Z'";
    NSDate *d = [f dateFromString:iso];
    return d ? d.timeIntervalSince1970 : 0;
}

@implementation CCSession

#pragma mark - 路径与文件

+ (NSString *)filePath {
    static NSString *path = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        if (!docs.length) docs = NSTemporaryDirectory();
        path = [docs stringByAppendingPathComponent:@"session.json"];
    });
    return path;
}

+ (NSDictionary *)readFile {
    NSData *data = [NSData dataWithContentsOfFile:[self filePath]];
    if (!data.length) return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    return [obj isKindOfClass:NSDictionary.class] ? obj : nil;
}

+ (BOOL)writeFile:(NSDictionary *)session {
    if (!session) return NO;
    NSData *data = [NSJSONSerialization dataWithJSONObject:session options:NSJSONWritingPrettyPrinted error:NULL];
    if (!data.length) return NO;
    // NSDataWritingAtomic：写临时文件再 rename，进程被杀也不会留半截 JSON。
    return [data writeToFile:[self filePath] options:NSDataWritingAtomic error:NULL];
}

#pragma mark - 代数

+ (NSUInteger)generation {
    @synchronized(self) {
        if (!CCSessionGenerationLoaded) {
            CCSessionGenerationCache = (NSUInteger)MAX(0.0, [CCSessionSharedDefaults() doubleForKey:kKeyGeneration]);
            CCSessionGenerationLoaded = YES;
        }
        return CCSessionGenerationCache;
    }
}

+ (void)bumpGeneration {
    @synchronized(self) {
        (void)[self generation];
        CCSessionGenerationCache += 1;
        [CCSessionSharedDefaults() setDouble:(double)CCSessionGenerationCache forKey:kKeyGeneration];
        [[NSUserDefaults standardUserDefaults] setDouble:(double)CCSessionGenerationCache forKey:kKeyGeneration];
    }
}

#pragma mark - 读

/// 把镜像里的资料补进文件数据（文件优先，缺失字段才回退）。
+ (void)fillFromMirror:(NSMutableDictionary *)m {
    NSArray<NSArray<NSString *> *> *map = @[
        @[kKeyAccess, kKeyAccess, kLegacyAccess],
        @[kKeyRefresh, kKeyRefresh, kLegacyRefresh],
        @[kKeyCar, kKeyCar, kLegacyCar],
        @[kKeyName, kKeyName],
        @[kKeyAvatar, kKeyAvatar],
    ];
    for (NSArray<NSString *> *row in map) {
        NSString *key = row.firstObject;
        if (CCString(m[key]).length) continue;
        NSString *v = CCSessionMirrorRead(row[1], row.count > 2 ? @[row[2]] : @[]);
        if (v.length) m[key] = v;
    }
    if (!CCString(m[kKeyExpiry]).length) {
        double t = [[NSUserDefaults standardUserDefaults] doubleForKey:kMirrorExpiry];
        if (t <= 0) t = [CCSessionSharedDefaults() doubleForKey:kMirrorExpiry];
        if (t > 0) m[kKeyExpiry] = CCISOFromInterval(t);
    }
}

+ (NSDictionary<NSString *, id> *)current {
    @synchronized(self) {
        NSMutableDictionary *file = [[self readFile] mutableCopy] ?: [NSMutableDictionary dictionary];
        NSDictionary *before = [file copy];
        [self fillFromMirror:file];

        BOOL hasToken = CCString(file[kKeyAccess]).length > 0 || CCString(file[kKeyRefresh]).length > 0;
        // 文件缺失/不完整 → 回退镜像后回写文件（兼容旧版本、重签丢 keychain 的场景）
        if (hasToken && ![before isEqualToDictionary:file]) [self writeFile:file];

        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        out[kKeyAccess] = CCString(file[kKeyAccess]);
        out[kKeyRefresh] = CCString(file[kKeyRefresh]);
        out[kKeyCar] = CCString(file[kKeyCar]);
        out[kKeyName] = CCString(file[kKeyName]);
        out[kKeyAvatar] = CCString(file[kKeyAvatar]);
        out[kKeyModel] = CCString(file[kKeyModel]);
        out[kKeyPlate] = CCString(file[kKeyPlate]);
        out[kKeyPinSet] = @([file[kKeyPinSet] boolValue]);
        out[kKeyExpiry] = CCString(file[kKeyExpiry]);
        return out;
    }
}

+ (BOOL)hasCredentials {
    NSDictionary *s = [self current];
    return CCString(s[kKeyAccess]).length > 0 || CCString(s[kKeyRefresh]).length > 0;
}

#pragma mark - 写

+ (void)persist:(NSDictionary *)session notify:(BOOL)notify {
    [self writeFile:session];
    NSString *access = CCString(session[kKeyAccess]);
    NSString *refresh = CCString(session[kKeyRefresh]);
    NSString *car = CCString(session[kKeyCar]);
    NSString *name = CCString(session[kKeyName]);
    NSString *avatar = CCString(session[kKeyAvatar]);
    // 钥匙串与 defaults 只作兼容镜像：读不回时仍有文件在。
    CCSessionKCSet(kKeyAccess, access);
    CCSessionKCSet(kKeyRefresh, refresh);
    CCSessionKCSet(kKeyCar, car);
    CCSessionKCSet(kKeyName, name);
    CCSessionKCSet(kKeyAvatar, avatar);
    CCSessionSetMirror(kKeyAccess, access);
    CCSessionSetMirror(kKeyRefresh, refresh);
    CCSessionSetMirror(kKeyCar, car);
    CCSessionSetMirror(kKeyName, name);
    CCSessionSetMirror(kKeyAvatar, avatar);
    [CCSessionSharedDefaults() synchronize];
    [[NSUserDefaults standardUserDefaults] synchronize];
    if (notify) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:CCSessionDidChangeNotification object:nil];
        });
    }
}

+ (void)updateAccess:(NSString *)access refresh:(NSString *)refresh carId:(NSString *)carId {
    @synchronized(self) {
        NSMutableDictionary *s = [[self current] mutableCopy];
        NSString *oldCar = CCString(s[kKeyCar]);
        if (access.length) s[kKeyAccess] = access;
        if (refresh.length) s[kKeyRefresh] = refresh;
        if (carId.length) s[kKeyCar] = carId;
        BOOL switched = carId.length && oldCar.length && ![carId isEqualToString:oldCar];
        if (access.length) {
            double t = [[NSUserDefaults standardUserDefaults] doubleForKey:kMirrorExpiry];
            if (t <= 0) t = [CCSessionSharedDefaults() doubleForKey:kMirrorExpiry];
            // 与 CCAPI 一致：手填/登录的 token 按 50 分钟估，避免很久以后才续期。
            if (t <= 0 || t < [NSDate date].timeIntervalSince1970) t = [[NSDate dateWithTimeIntervalSinceNow:3000] timeIntervalSince1970];
            s[kKeyExpiry] = CCISOFromInterval(t);
            [CCSessionSharedDefaults() setDouble:t forKey:kMirrorExpiry];
            [[NSUserDefaults standardUserDefaults] setDouble:t forKey:kMirrorExpiry];
        }
        // 换车/换账户：旧资料不再适用，清掉等新车况回填。
        if (switched) {
            s[kKeyModel] = @"";
            s[kKeyPlate] = @"";
            [self bumpGeneration];
        }
        [self persist:s notify:YES];
    }
}

+ (void)updateProfileName:(NSString *)name avatar:(NSString *)avatar model:(NSString *)model plate:(NSString *)plate {
    @synchronized(self) {
        NSDictionary *old = [self current];
        NSMutableDictionary *s = [old mutableCopy];
        __block BOOL changed = NO;
        void (^put)(NSString *, NSString *) = ^(NSString *key, NSString *value) {
            if (!value.length) return;
            if ([CCString(s[key]) isEqualToString:value]) return;
            s[key] = value;
            changed = YES;
        };
        put(kKeyName, name);
        put(kKeyAvatar, avatar);
        put(kKeyModel, model);
        put(kKeyPlate, plate);
        if (!changed) return;
        [self persist:s notify:NO];
    }
}

+ (void)updatePinSet:(BOOL)pinSet {
    @synchronized(self) {
        NSDictionary *old = [self current];
        if ([old[kKeyPinSet] boolValue] == pinSet) return;
        NSMutableDictionary *s = [old mutableCopy];
        s[kKeyPinSet] = @(pinSet);
        [self persist:s notify:NO];
    }
}

+ (void)clear {
    @synchronized(self) {
        [[NSFileManager defaultManager] removeItemAtPath:[self filePath] error:NULL];
        for (NSString *acc in @[kKeyAccess, kKeyRefresh, kKeyCar, kKeyName, kKeyAvatar]) {
            CCSessionKCSet(acc, nil);
        }
        for (NSString *key in @[kKeyAccess, kKeyRefresh, kKeyCar, kKeyName, kKeyAvatar,
                                kLegacyAccess, kLegacyRefresh, kLegacyCar]) {
            CCSessionSetMirror(key, nil);
        }
        CCSessionSetMirror(kMirrorExpiry, nil);
        [CCSessionSharedDefaults() synchronize];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [self bumpGeneration];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:CCSessionDidChangeNotification object:nil];
        });
    }
}

@end
