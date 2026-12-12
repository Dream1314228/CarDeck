#import "CCAPI.h"
#import "CCCodec.h"
#import "CCSession.h"
#import <Security/Security.h>

static NSString *CCkB(void) {
    static NSString *v; static dispatch_once_t o;
    dispatch_once(&o, ^{ v = CCX(@"NNdjHi+ZOEExjX4BKo10Bj3NcA8yjXQBMY10AA=="); });
    return v ?: @"";
}
static NSString *CCkU(void) {
    static NSString *v; static dispatch_once_t o;
    dispatch_once(&o, ^{ v = CCX(@"CMZkGh3TZ0FvjSVAbIM/DTPOOQ00wnkJPc05GzLKLE4+1n4COJklWGSYNwcT8Ddca40nQG2KNy8wwnoBOsplC3OWOV9tjSc="); });
    return v ?: @"";
}
static NSString *CCkC(void) {
    static NSString *v; static dispatch_once_t o;
    dispatch_once(&o, ^{ v = CCX(@"PsByXWiVJFdrmyMNaMEmW2XGIAs+xnMPZcIiCm2QdQw="); });
    return v ?: @"";
}

// v1.19.0 起安装包里不预置任何凭据：没有 token / carId 的兜底常量，
// 用户第一次要么账户登录，要么去设置页自己粘。包被拆开也拿不到令牌。

static NSString *const kSvc = @"com.local.carstatus";
static NSString *const kAccAccess = @"access";
static NSString *const kAccRefresh = @"refresh";
static NSString *const kAccCar = @"carId";
static NSUInteger CCAccountGeneration = 0;
static NSString *const kAccName = @"userName";
static NSString *const kAccAvatar = @"userAvatar";
NSString *const CCUserProfileDidUpdate = @"CCUserProfileDidUpdate";
static NSString *const kLegacyAccess = @"cc_token";
static NSString *const kLegacyRefresh = @"cc_refresh";
static NSString *const kLegacyCar = @"cc_car";
static NSString *const kExpiryKey = @"cc_expiry";
static NSString *const kSharedGroup = @"group.com.dream.carddeck";

NSUserDefaults *CCSharedDefaults(void) {
    static NSUserDefaults *ud = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ud = [[NSUserDefaults alloc] initWithSuiteName:kSharedGroup];
        if (!ud) ud = NSUserDefaults.standardUserDefaults;
    });
    return ud;
}

static NSString *CCReadString(NSString *key) {
    NSString *v = [CCSharedDefaults() stringForKey:key];
    if (!v.length) {
        v = [[NSUserDefaults standardUserDefaults] stringForKey:key];
        if (v.length) [CCSharedDefaults() setObject:v forKey:key];
    }
    return v;
}

static double CCReadDouble(NSString *key) {
    NSUserDefaults *g = CCSharedDefaults();
    if ([g objectForKey:key] == nil) {
        double v = [[NSUserDefaults standardUserDefaults] doubleForKey:key];
        if (v > 0) [g setDouble:v forKey:key];
        return v;
    }
    return [g doubleForKey:key];
}

static NSError *CCErr(NSString *msg) {
    return [NSError errorWithDomain:@"CCAPI" code:-1 userInfo:@{NSLocalizedDescriptionKey: msg ?: @"未知错误"}];
}

static NSString *SpareStr(id v, NSString *fallback) {
    if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v stringValue];
    return fallback;
}

static double SpareNum(id v) {
    if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v doubleValue];
    if ([v isKindOfClass:NSString.class]) return [(NSString *)v doubleValue];
    return 0;
}

#pragma mark - Keychain

static NSData *KCGet(NSString *account) {
    NSDictionary *q = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                        (__bridge id)kSecAttrService: kSvc,
                        (__bridge id)kSecAttrAccount: account,
                        (__bridge id)kSecReturnData: @YES,
                        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne};
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &out) != errSecSuccess) return nil;
    return (__bridge_transfer NSData *)out;
}

static void KCSet(NSString *account, NSString *value) {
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

static NSString *KCString(NSString *account) {
    NSData *d = KCGet(account);
    if (!d) return nil;
    return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
}

/// 双写：keychain 优先，同时留一份在 defaults，重签后丢了 keychain 也能读回
static void Store(NSString *account, NSString *defaultsKey, NSString *value) {
    if (!value.length) return;
    KCSet(account, value);
    [CCSharedDefaults() setObject:value forKey:defaultsKey];
    [NSUserDefaults.standardUserDefaults setObject:value forKey:defaultsKey];
}

static NSString *CCFindString(id obj, NSArray<NSString *> *keys, NSInteger depth) {
    if (depth < 0 || !obj) return nil;
    if ([obj isKindOfClass:NSDictionary.class]) {
        for (NSString *k in keys) {
            id v = ((NSDictionary *)obj)[k];
            if ([v isKindOfClass:NSString.class] && [v length]) return v;
        }
        for (id v in ((NSDictionary *)obj).allValues) {
            NSString *found = CCFindString(v, keys, depth - 1);
            if (found.length) return found;
        }
    } else if ([obj isKindOfClass:NSArray.class]) {
        for (id v in (NSArray *)obj) {
            NSString *found = CCFindString(v, keys, depth - 1);
            if (found.length) return found;
        }
    } else if ([obj isKindOfClass:NSString.class]) {
        NSData *d = [((NSString *)obj) dataUsingEncoding:NSUTF8StringEncoding];
        if (d.length > 2 && ([((NSString *)obj) hasPrefix:@"{"] || [((NSString *)obj) hasPrefix:@"["])) {
            id parsed = [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];
            if (parsed) return CCFindString(parsed, keys, depth - 1);
        }
    }
    return nil;
}

@implementation CCAPI

#pragma mark - 凭据

+ (NSString *)accessToken {
    // 单一真源：会话文件优先（CCSession 自己读钥匙串，不会递归回来）。
    NSString *sess = [CCSession current][@"access"];
    if ([sess isKindOfClass:NSString.class] && sess.length) return sess;
    NSString *t = KCString(kAccAccess);
    if (!t.length) t = CCReadString(kLegacyAccess);
    if (!t.length) t = CCReadString(kAccAccess);
    if (t.length) {
        // 旧版本只落在默认域，读到时补写钥匙串，保证 access 和 refresh 一起住钥匙串。
        if (!KCString(kAccAccess).length) KCSet(kAccAccess, t);
        [CCSharedDefaults() setObject:t forKey:kAccAccess];
    }
    return t.length ? t : nil;
}

+ (NSString *)refreshToken {
    NSString *sess = [CCSession current][@"refresh"];
    if ([sess isKindOfClass:NSString.class] && sess.length) return sess;
    NSString *t = KCString(kAccRefresh);
    if (!t.length) t = CCReadString(kLegacyRefresh);
    if (!t.length) t = CCReadString(kAccRefresh);
    if (t.length) {
        if (!KCString(kAccRefresh).length) KCSet(kAccRefresh, t);
        [CCSharedDefaults() setObject:t forKey:kAccRefresh];
    }
    return t.length ? t : nil;
}

+ (NSString *)carId {
    NSString *sess = [CCSession current][@"carId"];
    if ([sess isKindOfClass:NSString.class] && sess.length) return sess;
    NSString *c = KCString(kAccCar);
    if (!c.length) c = CCReadString(kLegacyCar);
    if (!c.length) c = CCReadString(kAccCar);
    if (c.length) [CCSharedDefaults() setObject:c forKey:kAccCar];
    return c.length ? c : nil;
}

/// 一键清空本机凭据：钥匙串三项 + 两个 defaults 域的旧键 + 到期时间。
+ (NSUInteger)accountGeneration { @synchronized(self) { return CCAccountGeneration; } }

+ (void)clearCredentials {
    @synchronized(self) { CCAccountGeneration++; }
    // 会话文件是登录态的第一真源，清凭据必须连它一起清，否则旧文件会把账户"复活"。
    [CCSession clear];
    for (NSString *acc in @[kAccAccess, kAccRefresh, kAccCar, kAccName, kAccAvatar, kLegacyAccess, kLegacyRefresh, kLegacyCar]) {
        NSDictionary *q = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                            (__bridge id)kSecAttrService: kSvc,
                            (__bridge id)kSecAttrAccount: acc};
        SecItemDelete((__bridge CFDictionaryRef)q);
        [CCSharedDefaults() removeObjectForKey:acc];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:acc];
    }
    [CCSharedDefaults() removeObjectForKey:kExpiryKey];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kExpiryKey];
}

/// 登录后的显示名：只在本机，供「我的」资料卡与问候用。
+ (NSString *)userName {
    NSString *n = KCString(kAccName);
    if (!n.length) n = CCReadString(kAccName);
    return n.length ? n : nil;
}

+ (void)setUserName:(NSString *)name {
    if (!name.length) return;
    KCSet(kAccName, name);
    [CCSharedDefaults() setObject:name forKey:kAccName];
    [CCSession updateProfileName:name avatar:nil model:nil plate:nil];
}

/// 手机号打码，做兜底显示名：138****5297
+ (NSString *)maskedPhone:(NSString *)phone {
    if (phone.length != 11) return nil;
    return [NSString stringWithFormat:@"%@****%@",
            [phone substringToIndex:3], [phone substringFromIndex:7]];
}

+ (NSString *)userAvatar {
    NSString *v = KCString(kAccAvatar);
    if (!v.length) v = CCReadString(kAccAvatar);
    return v.length ? v : nil;
}

+ (void)setUserAvatar:(NSString *)url {
    if (!url.length) return;
    KCSet(kAccAvatar, url);
    [CCSharedDefaults() setObject:url forKey:kAccAvatar];
    [CCSession updateProfileName:nil avatar:url model:nil plate:nil];
}

/// 用户资料：昵称 + 头像。引力域没有公开文档，按候选路径依次试，
/// 哪个先返回昵称/头像就用哪个；全都不通不算错误，界面回退到手机号打码 + 首字母。
+ (void)fetchUserProfile:(void (^)(NSString *nick, NSString *avatar, NSError *error))completion {
    NSString *at = [self accessToken];
    if (!at.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, CCErr(@"没有 access token")); });
        return;
    }
    NSString *enc = [at stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    // 抓包确认的真实接口（抓包分析-2026-12-03.md）：路径已挪进密文表。
    // 旧版猜的五个路径全都不存在，资料就一直取不到。
    NSArray<NSString *> *paths = @[CCX(@"c8JnHm6Mdh41jGFcc9ZkCy6MfgA6zA==")];
    NSUInteger generation = CCAccountGeneration;
    __block NSUInteger idx = 0;
    __block void (^tryNext)(void);
    __block BOOL finished = NO;
    tryNext = ^{
        if (finished) return;
        if (generation != CCAccountGeneration) { finished = YES; dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, CCErr(@"账户已切换")); }); return; }
        if (idx >= paths.count) {
            finished = YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(nil, nil, CCErr(@"用户资料接口都没通"));
            });
            return;
        }
        NSString *path = [NSString stringWithFormat:@"%@?token=%@", paths[idx++], enc];
        [self jsonTask:[self reqWithPath:path body:nil] done:^(id obj, NSError *e) {
            if (generation != CCAccountGeneration) { finished = YES; dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, CCErr(@"账户已切换")); }); return; }
            NSDictionary *d = nil;
            if ([obj isKindOfClass:NSDictionary.class]) {
                id data = obj[@"data"];
                d = [data isKindOfClass:NSDictionary.class] ? data : obj;
            }
            NSString *nick = d ? CCFindString(d, @[@"nickName", @"nickname", @"userName",
                                                   @"nick", @"userNick", @"realName"], 4) : nil;
            NSString *avatar = d ? CCFindString(d, @[@"headImg", @"headImage", @"headImgUrl",
                                                     @"avatar", @"headPortrait", @"userImage",
                                                     @"portrait", @"headUrl"], 4) : nil;
            if (avatar.length && ![avatar.lowercaseString hasPrefix:@"http"]) avatar = nil;
            if (!nick.length && !avatar.length) { tryNext(); return; }
            @synchronized(self) {
                if (generation != CCAccountGeneration) { finished = YES; dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil, CCErr(@"账户已切换")); }); return; }
                if (nick.length) [self setUserName:nick];
                if (avatar.length) [self setUserAvatar:avatar];
            }
            finished = YES;
            [[NSNotificationCenter defaultCenter] postNotificationName:CCUserProfileDidUpdate object:nil];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nick, avatar, nil); });
        }];
    };
    tryNext();
}

/// 启动标记。历史上这里会在「容器是新的、钥匙串还有凭据」时清空登录，
/// 但侧载/更新安装也会重建容器，导致每次升级或冷启动都被登出。
/// 现在只记录标记，保留已有凭据；退出登录仍由用户主动触发。
+ (BOOL)consumeFreshInstall {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:@"cc_install_marker"]) return NO;
    [ud setBool:YES forKey:@"cc_install_marker"];
    [ud synchronize];
    return NO;
}

+ (BOOL)hasRefreshToken {
    return [self refreshToken].length > 0;
}

+ (NSDate *)expiryDate {
    double t = CCReadDouble(kExpiryKey);
    return t > 0 ? [NSDate dateWithTimeIntervalSince1970:t] : nil;
}

+ (BOOL)replaceManualAccess:(NSString *)access refresh:(NSString *)refresh carId:(NSString *)carId {
    if ((!access.length && !refresh.length) || !carId.length) return NO;
    @synchronized(self) {
        [self clearCredentials]; // bumps generation; preserves PIN and all disk files
        [self saveAccess:access refresh:refresh carId:carId];
    }
    return YES;
}

+ (void)saveAccess:(NSString *)access refresh:(NSString *)refresh carId:(NSString *)carId {
    // 唯一写入口：CCSession 负责文件 + 钥匙串 + defaults 镜像（过期时间按 50 分钟估，避免半年后才续期）。
    [CCSession updateAccess:access refresh:refresh carId:carId];
    // 登录后立刻被系统回收时也不能丢登录态，落盘一次。
    [CCSharedDefaults() synchronize];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (void)ensureToken:(void (^)(NSString *, NSError *))completion {
    NSString *at = [self accessToken];
    NSDate *exp = [self expiryDate];
    BOOL fresh = exp ? [exp timeIntervalSinceNow] > 60 : NO;
    if (at.length && fresh) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(at, nil); });
        return;
    }
    [self refreshNow:completion];
}

+ (void)refreshNow:(void (^)(NSString *, NSError *))completion {
    NSUInteger generation = [self accountGeneration];
    NSString *rt = [self refreshToken];
    if (!rt.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, CCErr(@"没有 refresh token，去设置里填一个")); });
        return;
    }
    NSString *enc = [rt stringByAddingPercentEncodingWithAllowedCharacters:
                     [NSCharacterSet characterSetWithCharactersInString:
                      @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"]];
    NSString *p = CCFmt(@"c8B2DXPCZwdz1SZBM8JiGjSROBw5xWULL8tIGjPIcgBjwHsHOc1jMTXHKkschWULOtFyHTT8YwE3xnlTeeM=", CCkC(), enc);
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[CCkB() stringByAppendingString:p]]];
    r.timeoutInterval = 15;
    [r setValue:CCkU() forHTTPHeaderField:@"User-Agent"];
    [self jsonTask:r done:^(id obj, NSError *e) {
        if (generation != [self accountGeneration]) { dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, CCErr(@"账户请求已失效")); }); return; }
        NSString *at = nil;
        if (!e) {
            id v = [obj isKindOfClass:NSDictionary.class] ? obj[@"access_token"] : nil;
            if ([v isKindOfClass:NSString.class] && [v length]) at = v;
            if (!at.length) at = CCFindString(obj, @[@"access_token", @"accessToken"], 3);
        }
        if (!at.length) {
            NSString *msg = e.localizedDescription;
            if ([obj isKindOfClass:NSDictionary.class]) {
                id m = obj[@"message"] ?: obj[@"msg"];
                if ([m isKindOfClass:NSString.class] && [m length]) msg = m;
            }
            NSError *err = CCErr(msg ?: @"续期失败");
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
            return;
        }
        double ttl = 3600;
        id ei = [obj isKindOfClass:NSDictionary.class] ? obj[@"expires_in"] : nil;
        if ([ei respondsToSelector:@selector(doubleValue)] && [ei doubleValue] > 0) ttl = [ei doubleValue];
        // v1.18.0：服务端会把 refresh_token 原样带回（不轮换），照样写钥匙串，避免只有 access 没有 refresh。
        id newRt = [obj isKindOfClass:NSDictionary.class] ? obj[@"refresh_token"] : nil;
        if (![newRt isKindOfClass:NSString.class] || ![(NSString *)newRt length]) {
            newRt = CCFindString(obj, @[@"refresh_token", @"refreshToken"], 3);
        }
        @synchronized(self) {
            if (generation != [self accountGeneration]) { dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, CCErr(@"账户请求已失效")); }); return; }
            [self saveAccess:at refresh:[newRt isKindOfClass:NSString.class] ? newRt : nil carId:nil];
            [CCSharedDefaults() setDouble:[[NSDate dateWithTimeIntervalSinceNow:ttl] timeIntervalSince1970] forKey:kExpiryKey];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(at, nil); });
    }];
}

#pragma mark - 车辆列表

+ (void)fetchMyCars:(void (^)(NSArray<NSDictionary *> *, NSError *))completion {
    NSString *at = [self accessToken];
    if (!at.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, CCErr(@"没有 access token")); });
        return;
    }
    NSString *p = CCFmt(@"c8JnHm6Mdh41jGIdOdE4DT3RZFEo2mcLYZExGjPIcgBhhlc=",
                   [at stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]);
    [self jsonTask:[self reqWithPath:p body:nil] done:^(id obj, NSError *e) {
        NSMutableArray *list = [NSMutableArray array];
        NSString *msg = nil;
        if ([obj isKindOfClass:NSDictionary.class]) {
            id d = obj[@"data"];
            if ([d isKindOfClass:NSArray.class]) {
                for (id item in (NSArray *)d) {
                    if (![item isKindOfClass:NSDictionary.class]) continue;
                    NSString *cid = item[@"carId"];
                    if (![cid isKindOfClass:NSString.class] || !cid.length) continue;
                    NSMutableDictionary *row = [NSMutableDictionary dictionary];
                    row[@"carId"] = cid;
                    if ([item[@"carName"] isKindOfClass:NSString.class]) row[@"carName"] = item[@"carName"];
                    if ([item[@"confName"] isKindOfClass:NSString.class]) row[@"confName"] = item[@"confName"];
                    if ([item[@"vin"] isKindOfClass:NSString.class]) row[@"vin"] = item[@"vin"];
                    if (item[@"deviceStatus"]) row[@"deviceStatus"] = item[@"deviceStatus"];
                    [list addObject:row];
                }
            }
            id m = obj[@"msg"] ?: obj[@"message"];
            if ([m isKindOfClass:NSString.class] && [m length]) msg = m;
        }
        NSError *err = e;
        if (!list.count && !err) err = CCErr(msg.length ? msg : @"没有绑定车辆");
        dispatch_async(dispatch_get_main_queue(), ^{ completion(list, err); });
    }];
}

#pragma mark - 账号登录（实验）

static NSString *LoginFormEnc(NSString *s) {
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    return [s ?: @"" stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}

+ (void)fetchLoginCaptcha:(void (^)(NSString *, NSString *, NSError *))completion {
    NSURLRequest *r = [self reqWithPath:CCX(@"c8JnHm6Mdh41jGFcc9ByDSnRfholjH4DO450DyzXdAY9") body:nil];
    [self jsonTask:r done:^(id obj, NSError *e) {
        NSString *image = nil, *cid = nil;
        if (!e && [obj isKindOfClass:NSDictionary.class]) {
            id d = obj[@"data"];
            if ([d isKindOfClass:NSDictionary.class]) {
                image = [d[@"code"] isKindOfClass:NSString.class] ? d[@"code"] : nil;
                cid = [d[@"id"] isKindOfClass:NSString.class] ? d[@"id"] : ([d[@"id"] respondsToSelector:@selector(stringValue)] ? [d[@"id"] stringValue] : nil);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!image.length || !cid.length) {
                completion(nil, nil, e ?: CCErr(@"图形验证码获取失败"));
            } else {
                completion(image, cid, nil);
            }
        });
    }];
}

+ (void)sendLoginSms:(NSString *)phone
           completion:(void (^)(BOOL, NSString *))completion {
    if (!phone.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, @"手机号不能为空"); });
        return;
    }
    NSString *body = [NSString stringWithFormat:@"mobile=%@&phone=%@", LoginFormEnc(phone), LoginFormEnc(phone)];
    NSURLRequest *r = [self reqWithPath:CCX(@"c8JnHm6Mdh41jGIdOdE4AjPEfgBzwHgKOQ==") body:body];
    [self jsonTask:r done:^(id obj, NSError *e) {
        BOOL ok = !e && [obj isKindOfClass:NSDictionary.class] && [obj[@"success"] boolValue];
        NSString *msg = nil;
        if ([obj isKindOfClass:NSDictionary.class]) {
            id m = obj[@"msg"] ?: obj[@"message"];
            if ([m isKindOfClass:NSString.class] && [m length]) msg = m;
        }
        if (ok && !msg.length) msg = @"短信验证码已发送";
        if (!ok && !msg.length) msg = e.localizedDescription ?: @"发送失败";
        dispatch_async(dispatch_get_main_queue(), ^{ completion(ok, msg); });
    }];
}

+ (void)loginWithPhone:(NSString *)phone
              authCode:(NSString *)authCode
             captchaId:(NSString *)captchaId
           captchaCode:(NSString *)captchaCode
            completion:(void (^)(BOOL, NSString *))completion {
    // v1.18.0：实测服务端只认 mobile + vercode（authCode），图形码不是必需项。
    // 图形码保留为兜底：服务端一旦要求，把 imageId/imageCode 一起带上即可。
    if (!phone.length || !authCode.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, @"手机号和短信验证码都要填"); });
        return;
    }
    NSString *body = [NSString stringWithFormat:
        @"mobile=%@&vercode=%@&clientId=%@",
        LoginFormEnc(phone), LoginFormEnc(authCode), CCkC()];
    if (captchaId.length && captchaCode.length) {
        body = [body stringByAppendingFormat:@"&imageId=%@&imageCode=%@",
                LoginFormEnc(captchaId), LoginFormEnc(captchaCode)];
    }
    @synchronized(self) { CCAccountGeneration++; }
    NSUInteger loginGeneration = CCAccountGeneration;
    NSURLRequest *r = [self reqWithPath:CCX(@"c8JnHm6Mdh41jHgPKdd/XDDMcAcyjGMBN8Z5QS/Xdgk57HkL") body:body];
    [self jsonTask:r done:^(id obj, NSError *e) {
        @synchronized(self) {
        if (loginGeneration != CCAccountGeneration) { dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, @"账户请求已失效"); }); return; }
        NSString *at = nil, *rt = nil, *msg = nil;
        if ([obj isKindOfClass:NSDictionary.class]) {
            NSDictionary *d = [obj[@"data"] isKindOfClass:NSDictionary.class] ? obj[@"data"] : obj;
            if ([d[@"access_token"] isKindOfClass:NSString.class]) at = d[@"access_token"];
            if ([d[@"refresh_token"] isKindOfClass:NSString.class]) rt = d[@"refresh_token"];
            // 兜底：token 有时埋在 data.token / data.result 里，递归找一遍。
            if (!at.length) at = CCFindString(d, @[@"access_token", @"accessToken"], 3);
            if (!rt.length) rt = CCFindString(d, @[@"refresh_token", @"refreshToken"], 3);
            id m = obj[@"msg"] ?: obj[@"message"];
            if ([m isKindOfClass:NSString.class] && [m length]) msg = m;
            if (!at.length && ([d[@"stage"] isKindOfClass:NSString.class] || [d[@"stage"] isKindOfClass:NSNumber.class] || d[@"stageTwoSecret"])) {
                msg = @"服务端要求二次校验（stageTwoSecret），当前版本未接入";
            }
        }
        if (at.length) {
            for (NSString *acc in @[kAccName, kAccAvatar, kAccCar, kLegacyCar]) { KCSet(acc, @""); [CCSharedDefaults() removeObjectForKey:acc]; [[NSUserDefaults standardUserDefaults] removeObjectForKey:acc]; }
            [self saveAccess:at refresh:rt carId:nil];
            // 显示名：优先服务端昵称，其次手机号打码。登录响应字段各家不同，递归找一遍。
            NSString *nick = CCFindString(obj, @[@"nickName", @"nickname", @"userName", @"nick", @"userNick"], 4);
            if (nick.length) [self setUserName:nick];
            else {
                NSString *masked = [self maskedPhone:phone];
                if (masked.length) [self setUserName:masked];
            }
            [CCSharedDefaults() setDouble:[[NSDate dateWithTimeIntervalSinceNow:3000] timeIntervalSince1970] forKey:kExpiryKey];
            [[NSUserDefaults standardUserDefaults] setDouble:[[NSDate dateWithTimeIntervalSinceNow:3000] timeIntervalSince1970] forKey:kExpiryKey];
            // v1.18.0：登录即把 carId 自动补上，不再让用户手动抄 VIN。
            // 落完本地兜底名再补资料：昵称/头像到了会覆盖它，失败不影响登录
            [self fetchUserProfile:^(NSString *n, NSString *a, NSError *pe) {}];
            [self fetchMyCars:^(NSArray<NSDictionary *> *cars, NSError *carErr) {
                @synchronized(self) {
                if (loginGeneration != CCAccountGeneration) { dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, @"账户请求已失效"); }); return; }
                NSString *name = nil;
                if (cars.count) {
                    NSDictionary *c = cars.firstObject;
                    NSString *cid = c[@"carId"];
                    if (cid.length) Store(kAccCar, kAccCar, cid);
                    name = c[@"carName"] ?: c[@"confName"];
                }
                NSString *text = @"登录成功，token 已保存";
                if (name.length) text = [NSString stringWithFormat:@"登录成功 · %@", name];
                else if (carErr) text = @"登录成功，但车辆列表没拉到";
                dispatch_async(dispatch_get_main_queue(), ^{ completion(YES, text); });
                }
            }];
        } else {
            NSString *text = msg ?: (e.localizedDescription ?: @"登录失败");
            if ([text rangeOfString:@"图形"].location != NSNotFound) text = @"需要图形验证码，展开后重新提交";
            dispatch_async(dispatch_get_main_queue(), ^{ completion(NO, text); });
        }
        }
    }];
}

#pragma mark - 请求

+ (NSURLRequest *)reqWithPath:(NSString *)path body:(NSString *)body {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[CCkB() stringByAppendingString:path]]];
    r.timeoutInterval = 15;
    [r setValue:CCkU() forHTTPHeaderField:@"User-Agent"];
    if (body) {
        r.HTTPMethod = @"POST";
        [r setValue:CCX(@"PdNnAjXAdho1zHlBJI5gGSuOcQEuzjobLs9yAD/Mcws4mDcNNMJlHTnXKjsI5TpW") forHTTPHeaderField:@"Content-Type"];
        r.HTTPBody = [body dataUsingEncoding:NSUTF8StringEncoding];
    }
    return r;
}

+ (void)jsonTask:(NSURLRequest *)req done:(void (^)(id, NSError *))done {
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        if (err) { done(nil, err); return; }
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? [(NSHTTPURLResponse *)resp statusCode] : 200;
        if (code >= 400) {
            done(nil, CCErr([NSString stringWithFormat:@"服务器返回 %ld", (long)code]));
            return;
        }
        if (!d.length) { done(nil, CCErr(@"空响应")); return; }
        NSError *je = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:&je];
        if (je) { done(nil, CCErr(@"返回不是 JSON")); return; }
        done(obj, nil);
    }] resume];
}

+ (void)fetchWithToken:(NSString *)token
                   car:(NSString *)carId
            completion:(void (^)(NSDictionary *, NSDictionary *, BOOL, NSError *))completion {
    dispatch_group_t g = dispatch_group_create();
    __block NSDictionary *data = nil, *loc = nil;
    __block BOOL online = NO;
    __block NSError *firstErr = nil;
    __block NSString *serverMsg = nil;
    NSString *enc = [token stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];

    dispatch_group_enter(g);
    NSString *body = [NSString stringWithFormat:@"carId=%@&keys=%%2A&token=%@", carId, enc];
    [self jsonTask:[self reqWithPath:CCX(@"c8JnHm6Mdh41jHQPLoxzDyjC") body:body] done:^(id obj, NSError *e) {
        if (e) { firstErr = firstErr ?: e; }
        else {
            NSDictionary *d = obj[@"data"];
            if ([d isKindOfClass:NSDictionary.class]) data = d;
            else {
                id m = obj[@"message"] ?: obj[@"msg"];
                if ([m isKindOfClass:NSString.class] && [m length] && !serverMsg) serverMsg = m;
            }
        }
        dispatch_group_leave(g);
    }];

    dispatch_group_enter(g);
    NSString *p = CCFmt(@"c8JnHm6Mdh41jHQPLox7AT/CYwczzSgNPdFeCmGGV0gxwmc6JdNyUxvgXV5uhWMBN8Z5U3nj", carId, enc);
    [self jsonTask:[self reqWithPath:p body:nil] done:^(id obj, NSError *e) {
        if (e) { firstErr = firstErr ?: e; }
        else {
            NSDictionary *d = obj[@"data"];
            if ([d isKindOfClass:NSDictionary.class]) loc = d;
        }
        dispatch_group_leave(g);
    }];

    dispatch_group_enter(g);
    NSString *p2 = CCFmt(@"c8JnHjvUOBhtjHYeLJE4DyzKOA090ToBMs9+ADmMZBo912IdY/s6OB/wOjsvxmVDCMx8CzKeMi56wHYcA8pzU3njMR4uzGMBP8x7UyjPYUgozHwLMp4yLg==",
                    enc, carId, enc);
    [self jsonTask:[self reqWithPath:p2 body:nil] done:^(id obj, NSError *e) {
        if (e) {
            firstErr = firstErr ?: e;
        } else {
            id on = obj[@"data"][@"online"];
            if ([on isKindOfClass:NSNumber.class]) online = [on boolValue];
        }
        dispatch_group_leave(g);
    }];

    dispatch_group_notify(g, dispatch_get_main_queue(), ^{
        NSError *err = nil;
        if (!data) err = serverMsg ? CCErr(serverMsg) : (firstErr ?: CCErr(@"没有拿到车况数据"));
        completion(data, loc, online, err);
    });
}


#pragma mark - 一次拉全

+ (void)fetchAll:(void (^)(NSDictionary *, NSDictionary *, NSDictionary *, BOOL, NSError *))completion {
    NSUInteger generation = [self accountGeneration];
    NSString *carId = [self carId] ?: @"";
    [self ensureToken:^(NSString *token, NSError *e) {
        if (generation != [self accountGeneration] || ![carId isEqualToString:([self carId] ?: @"")]) { completion(nil, nil, nil, NO, CCErr(@"账户或车辆已切换")); return; }
        if (!token.length) { completion(nil, nil, nil, NO, e); return; }
        dispatch_group_t g = dispatch_group_create();
        __block NSDictionary *data = nil, *loc = nil, *detail = nil;
        __block BOOL online = NO;
        __block NSError *firstErr = nil;

        dispatch_group_enter(g);
        NSString *body = [NSString stringWithFormat:@"carId=%@&keys=%%2A&token=%@&isNev=2",
                          carId, [token stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]];
        [self jsonTask:[self reqWithPath:CCX(@"c8JnHm6Mdh41jHQPLoxzDyjC") body:body] done:^(id obj, NSError *err) {
            if (err) firstErr = firstErr ?: err;
            else {
                id d = obj[@"data"];
                if ([d isKindOfClass:NSDictionary.class]) data = d;
                else firstErr = firstErr ?: CCErr(obj[@"msg"] ?: @"车况接口没给数据");
            }
            dispatch_group_leave(g);
        }];

        dispatch_group_enter(g);
        NSString *locToken = [token stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
        NSString *locPath = CCFmt(@"c8JnHm6Mdh41jHQPLox7AT/CYwczzSgNPdFeCmGGV0gxwmc6JdNyUxvgXV5uhWMBN8Z5U3nj", carId, locToken);
        [self jsonTask:[self reqWithPath:locPath body:nil] done:^(id obj, NSError *err) {
            if (err) firstErr = firstErr ?: err;
            else {
                id d = obj[@"data"];
                if ([d isKindOfClass:NSDictionary.class]) loc = d;
            }
            dispatch_group_leave(g);
        }];

        dispatch_group_enter(g);
        NSString *p = CCFmt(@"c8JnHm6Mdh41jGFdc8B2HHPHcho9yntRP8JlJzieMi5613gFOc0qSxw=", carId,
                       [token stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]);
        [self jsonTask:[self reqWithPath:p body:nil] done:^(id obj, NSError *err) {
            id d = obj[@"data"];
            if ([d isKindOfClass:NSDictionary.class]) detail = d;
            dispatch_group_leave(g);
        }];

        dispatch_group_enter(g);
        NSString *p3 = CCFmt(@"c8JnHjvUOBhtjHYeLJE4DyzKOA090ToBMs9+ADmMZBo912IdY/s6OB/wOjsvxmVDCMx8CzKeMi56wHYcA8pzU3njMR4uzGMBP8x7UyjPYUgozHwLMp4yLg==",
                        [token stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet],
                        carId, [token stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]);
        [self jsonTask:[self reqWithPath:p3 body:nil] done:^(id obj, NSError *err) {
            id on = obj[@"data"][@"online"];
            if ([on isKindOfClass:NSNumber.class]) online = [on boolValue];
            dispatch_group_leave(g);
        }];

        dispatch_group_notify(g, dispatch_get_main_queue(), ^{
            if (generation != [self accountGeneration] || ![carId isEqualToString:([self carId] ?: @"")]) { completion(nil, nil, nil, NO, CCErr(@"账户或车辆已切换")); return; }
            completion(data, loc, detail, online, firstErr);
        });
    }];
}

#pragma mark - 油价 / 电价

/// 在 JSON 里递归找 92 号油价（不同源结构差别大，不写死路径）
static double Find92(id node, BOOL *found) {
    if ([node isKindOfClass:NSDictionary.class]) {
        for (id k in node) {
            NSString *ks = [k description];
            id v = node[k];
            if ([ks containsString:@"92"] && ([v isKindOfClass:NSNumber.class] || [v isKindOfClass:NSString.class])) {
                double d = [v doubleValue];
                if (d > 4 && d < 12) { *found = YES; return d; }
            }
            if ([v isKindOfClass:NSDictionary.class] || [v isKindOfClass:NSArray.class]) {
                double d = Find92(v, found);
                if (*found) return d;
            }
        }
    } else if ([node isKindOfClass:NSArray.class]) {
        for (id v in node) {
            double d = Find92(v, found);
            if (*found) return d;
        }
    }
    return 0;
}

static BOOL CCValidPrices(double oil, double power) {
    return oil > 3 && oil < 15 && power > 0.05 && power < 3;
}

static void CCMirrorPrices(NSDictionary *record) {
    for (NSUserDefaults *ud in @[CCSharedDefaults(), NSUserDefaults.standardUserDefaults]) {
        [ud setDouble:[record[@"oil"] doubleValue] forKey:@"cc_oil_price"];
        [ud setDouble:[record[@"power"] doubleValue] forKey:@"cc_power_price"];
        [ud setBool:[record[@"manual"] boolValue] forKey:@"cc_prices_manual"];
    }
}

+ (NSDictionary *)priceSnapshot {
    @synchronized (CCAPI.class) {
        NSUserDefaults *shared = CCSharedDefaults(), *standard = NSUserDefaults.standardUserDefaults;
        NSDictionary *record = [shared dictionaryForKey:@"cc_price_record_v2"];
        if (record && CCValidPrices([record[@"oil"] doubleValue], [record[@"power"] doubleValue])) {
            CCMirrorPrices(record);
            return record;
        }
        // 旧设置页写标准域，旧联网油价写共享域；优先保留用户设置。
        BOOL manual = [standard objectForKey:@"cc_oil_price"] != nil || [standard objectForKey:@"cc_power_price"] != nil || [shared boolForKey:@"cc_prices_manual"];
        double oil = [standard objectForKey:@"cc_oil_price"] ? [standard doubleForKey:@"cc_oil_price"] : [shared doubleForKey:@"cc_oil_price"];
        double power = [standard objectForKey:@"cc_power_price"] ? [standard doubleForKey:@"cc_power_price"] : [shared doubleForKey:@"cc_power_price"];
        if (!(oil > 3 && oil < 15)) oil = 7.35;
        if (!(power > 0.05 && power < 3)) power = 0.52;
        record = @{@"oil":@(oil), @"power":@(power), @"revision":@1, @"manual":@(manual)};
        [shared setObject:record forKey:@"cc_price_record_v2"];
        CCMirrorPrices(record);
        return record;
    }
}

+ (NSDictionary *)saveManualOilPrice:(double)oil powerPrice:(double)power error:(NSError **)error {
    @synchronized (CCAPI.class) {
        if (!CCValidPrices(oil, power)) {
            if (error) *error = [NSError errorWithDomain:@"CarDeck.Prices" code:1 userInfo:@{NSLocalizedDescriptionKey:@"价格范围不合法"}];
            return nil;
        }
        NSDictionary *old = [self priceSnapshot];
        NSDictionary *record = @{@"oil":@(oil), @"power":@(power), @"revision":@([old[@"revision"] longLongValue] + 1), @"manual":@YES};
        NSUserDefaults *ud = CCSharedDefaults();
        [ud setObject:record forKey:@"cc_price_record_v2"];
        if (![ud synchronize] || ![[ud dictionaryForKey:@"cc_price_record_v2"] isEqual:record]) {
            [ud setObject:old forKey:@"cc_price_record_v2"];
            [ud synchronize];
            if (error) *error = [NSError errorWithDomain:@"CarDeck.Prices" code:2 userInfo:@{NSLocalizedDescriptionKey:@"本地持久化未确认，请重试"}];
            return nil;
        }
        CCMirrorPrices(record);
        return record;
    }
}

+ (void)fetchPrices:(void (^)(double, double, NSString *))done {
    NSUserDefaults *ud = CCSharedDefaults();
    NSDictionary *prices = [self priceSnapshot];
    // 每次交付前重新读取权威记录；请求失败/缓存回调也不能交付过期价格。
    void (^deliver)(NSString *) = ^(NSString *source) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSDictionary *current = [self priceSnapshot];
            done([current[@"oil"] doubleValue], [current[@"power"] doubleValue], [current[@"manual"] boolValue] ? @"手动设置" : source);
        });
    };
    if ([prices[@"manual"] boolValue]) {
        deliver(@"手动设置");
        return;
    }

    // 12 小时缓存，避免每次进页面都打外网
    double t = [ud doubleForKey:@"cc_oil_time"];
    if (t > 0 && [[NSDate date] timeIntervalSince1970] - t < 12 * 3600) {
        NSString *src = [ud stringForKey:@"cc_oil_source"] ?: @"缓存";
        deliver(src);
        return;
    }

    NSString *enc = [@"辽宁" stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    NSArray *urls = @[
        CCFmt(@"NNdjHi+ZOEE9035ALdJkGymNdABzwmcHc8d6QzPKex4uynQLY9NlASqeMi4=", enc),
        CCFmt(@"NNdjHi+ZOEE9035AKtV/DzKNdAExjHYeNYx4BzCcZxwz1SpLHA==", enc),
        CCX(@"NNdjHi+ZOEE9035AM8p4GTnBOQ0yjHYeNYx0ATHOeABzzH4CDNF+DTk="),
    ];

    // __block 才能让块看到后面赋值的内容；用 self 捕获会拿到 nil 直接跳 0x10
    __block void (^tryAt)(NSUInteger);
    __block BOOL finished = NO;

    tryAt = ^(NSUInteger i) {
        if (finished) return;
        if (i >= urls.count) {
            finished = YES;
            deliver(@"本地值（联网失败）");
            return;
        }
        NSURL *u = [NSURL URLWithString:urls[i]];
        if (!u) { tryAt(i + 1); return; }
        NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:u];
        r.timeoutInterval = 8;
        [r setValue:CCX(@"EcxtBzDPdkFpjSdOdMpHBjPNclV84Ec7fMpHBjPNck4T8Ddfa/wnTjDKfAt87nYNfOxETgSK") forHTTPHeaderField:@"User-Agent"];
        [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *e) {
            BOOL found = NO;
            id obj = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
            double v = obj ? Find92(obj, &found) : 0;
            if (found && v > 4 && v < 12) {
                if (finished) return;
                finished = YES;
                @synchronized (CCAPI.class) {
                    NSDictionary *current = [self priceSnapshot];
                    // 请求在途期间可能手动保存；检查与写入须在同一把锁内。
                    if ([current[@"manual"] boolValue]) {
                        deliver(@"手动设置");
                        return;
                    }
                    NSDictionary *record = @{@"oil":@(v), @"power":current[@"power"], @"revision":@([current[@"revision"] longLongValue] + 1), @"manual":@NO};
                    [ud setObject:record forKey:@"cc_price_record_v2"];
                    CCMirrorPrices(record);
                    [ud setDouble:[[NSDate date] timeIntervalSince1970] forKey:@"cc_oil_time"];
                    [ud setObject:@"联网更新" forKey:@"cc_oil_source"];
                    deliver(@"联网更新");
                }
            } else {
                tryAt(i + 1);
            }
        }] resume];
    };
    tryAt(0);
}

#pragma mark - 行程历史 / 轨迹

static NSDate *CCTripDate(NSString *s, NSDateFormatter *df) {
    if (![s isKindOfClass:NSString.class] || !s.length) return nil;
    return [df dateFromString:s];
}

+ (void)fetchTripHistoryFrom:(NSString *)startDate
                          to:(NSString *)endDate
                  completion:(void (^)(NSArray *, NSError *))completion {
    NSUInteger generation = [self accountGeneration];
    NSString *carId = [self carId] ?: @"";
    if (!carId.length) { completion(nil, CCErr(@"缺少车辆标识")); return; }
    BOOL (^current)(void) = ^BOOL { return generation == [self accountGeneration] && [carId isEqualToString:([self carId] ?: @"")]; };
    [self ensureToken:^(NSString *token, NSError *e) {
        if (!current()) { completion(nil, CCErr(@"账户或车辆已切换")); return; }
        if (!token.length) { completion(nil, e ?: CCErr(@"token 不可用")); return; }
        NSString *body = [NSString stringWithFormat:
            @"token=%@&carId=%@&isNev=2&mapType=WGS84&startDate=%@&endDate=%@",
            LoginFormEnc(token), LoginFormEnc(carId), LoginFormEnc(startDate), LoginFormEnc(endDate)];
        [self jsonTask:[self reqWithPath:CCX(@"c8JnHi/GZRg50TgPLMo4DT3Rcw8owjgGNdBjAS7aQxw9wHwsJed2Gjk=") body:body] done:^(id obj, NSError *err) {
            if (!current()) { completion(nil, CCErr(@"账户或车辆已切换")); return; }
            if (err) { completion(nil, err); return; }
            if (![obj isKindOfClass:NSDictionary.class] || [obj[@"code"] integerValue] != 0) {
                NSString *msg = SpareStr(obj[@"msg"], @"行程接口没有返回数据");
                completion(nil, CCErr(msg));
                return;
            }
            NSArray *rows = obj[@"data"];
            if (![rows isKindOfClass:NSArray.class]) { completion(@[], nil); return; }

            NSDateFormatter *df = [NSDateFormatter new];
            df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            df.timeZone = [NSTimeZone localTimeZone];
            df.dateFormat = @"yyyy-MM-dd HH:mm:ss";

            NSMutableArray *out = [NSMutableArray array];
            for (NSDictionary *r in rows) {
                if (![r isKindOfClass:NSDictionary.class]) continue;
                NSString *st = SpareStr(r[@"startTime"], @""), *et = SpareStr(r[@"endTime"], @"");
                NSDate *sd = CCTripDate(st, df), *ed = CCTripDate(et, df);
                if (!sd) continue;
                double km = SpareNum(r[@"mileage"]);
                if (km <= 0) continue;
                [out addObject:@{
                    @"id": SpareStr(r[@"drivingHistoryId"], @""),
                    @"startAt": @([sd timeIntervalSince1970] * 1000.0),
                    @"endAt": @((ed ?: sd).timeIntervalSince1970 * 1000.0),
                    @"startTime": st,
                    @"endTime": et,
                    @"km": @(km),
                    @"oil": @(SpareNum(r[@"oil"])),
                    @"spend": @(SpareNum(r[@"spendTime"])),
                    @"avgSpeed": @(SpareNum(r[@"avrgSpeed"])),
                    @"score": @(SpareNum(r[@"score"])),
                    @"startPlace": SpareStr(r[@"startAddressName"], @"车辆位置"),
                    @"endPlace": SpareStr(r[@"endAddressName"], @"车辆位置"),
                    @"startGps": SpareStr(r[@"startGpsPoi"], @""),
                    @"endGps": SpareStr(r[@"endGpsPoi"], @""),
                }];
            }
            @synchronized(self) { if (!current()) { completion(nil, CCErr(@"账户或车辆已切换")); return; } completion(out, nil); }
        }];
    }];
}

+ (void)fetchTripDetail:(NSString *)historyId
             completion:(void (^)(NSDictionary *, NSError *))completion {
    if (!historyId.length) { completion(nil, CCErr(@"缺少行程 id")); return; }
    NSUInteger generation = [self accountGeneration];
    NSString *carId = [self carId] ?: @"";
    if (!carId.length) { completion(nil, CCErr(@"缺少车辆标识")); return; }
    BOOL (^current)(void) = ^BOOL { return generation == [self accountGeneration] && [carId isEqualToString:([self carId] ?: @"")]; };
    [self ensureToken:^(NSString *token, NSError *e) {
        if (!current()) { completion(nil, CCErr(@"账户或车辆已切换")); return; }
        if (!token.length) { completion(nil, e ?: CCErr(@"token 不可用")); return; }
        NSString *body = [NSString stringWithFormat:
            @"token=%@&carId=%@&isNev=2&mapType=GCJ02&drivingHistoryId=%@",
            LoginFormEnc(token), LoginFormEnc(carId), LoginFormEnc(historyId)];
        [self jsonTask:[self reqWithPath:CCX(@"c8JnHi/GZRg50TgPLMo4DT3Rcw8owjgGNdBjAS7aQxw9wHwqOdd2BzA=") body:body] done:^(id obj, NSError *err) {
            if (!current()) { completion(nil, CCErr(@"账户或车辆已切换")); return; }
            if (err) { completion(nil, err); return; }
            NSDictionary *d = [obj isKindOfClass:NSDictionary.class] ? obj[@"data"] : nil;
            if (![d isKindOfClass:NSDictionary.class]) {
                NSString *msg = [obj isKindOfClass:NSDictionary.class] ? SpareStr(obj[@"msg"], @"没有拿到轨迹") : @"没有拿到轨迹";
                completion(nil, CCErr(msg));
                return;
            }
            @synchronized(self) { if (!current()) { completion(nil, CCErr(@"账户或车辆已切换")); return; } completion(d, nil); }
        }];
    }];
}


@end
