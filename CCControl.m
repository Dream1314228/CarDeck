#import "CCControl.h"
#import "CCAPI.h"
#import "CCCodec.h"
#import <Security/Security.h>
#import <UIKit/UIKit.h>

static NSString *CCcB(void) {
    static NSString *v; static dispatch_once_t o;
    dispatch_once(&o, ^{ v = CCX(@"NNdjHi+ZOEExjX4BKo10Bj3NcA8yjXQBMY10AA=="); });
    return v ?: @"";
}
static NSString *CCcU(void) {
    static NSString *v; static dispatch_once_t o;
    dispatch_once(&o, ^{ v = CCX(@"CMZkGh3TZ0FvjSVAbIM/DTPOOQ00wnkJPc05GzLKLE4+1n4COJklWGSYNwcT8Ddca40nQG2KNy8wwnoBOsplC3OWOV9tjSc="); });
    return v ?: @"";
}
static NSString *const kSvc = @"com.local.carstatus";
static NSString *const kPinAcc = @"pin";
static NSString *staticLastPlain = nil;

static NSError *CErr(NSString *m) {
    return [NSError errorWithDomain:@"CCControl" code:-1
                           userInfo:@{NSLocalizedDescriptionKey: m ?: @"未知错误"}];
}

/// type 才是下发给 TBOX 的指令名。UI 里习惯把 type 写成 car/air 这类分组，
/// 这里统一归一化：分组名一律用 cmd 覆盖。
static NSString *CCNormalizeType(NSString *type, NSString *cmd) {
    if (!type.length) return cmd ?: @"";
    if ([type isEqualToString:@"car"] || [type isEqualToString:@"air"]) return cmd ?: @"";
    return type;
}

/// RFC3986 严格编码：只留 unreserved（A-Za-z0-9-._~）。
/// 不能用 URLQueryAllowedCharacterSet —— 它放行 "+"，而 base64 里的 "+"
/// 到了服务端会被当成空格，密文就废了（实测：raw "+" → code 1 解密失败）。
static NSString *StrictEnc(NSString *s) {
    static NSCharacterSet *safe = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        safe = [NSCharacterSet characterSetWithCharactersInString:
                @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    });
    return [s stringByAddingPercentEncodingWithAllowedCharacters:safe] ?: @"";
}

static NSString *Enc(NSString *s) {
    return StrictEnc(s);
}

static NSString *B64(NSData *d) {
    return [d base64EncodedStringWithOptions:0];
}

#pragma mark - 基础请求

static void CCTask(NSURLRequest *req, void (^done)(id obj, NSError *e)) {
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *err) {
        if (err) { done(nil, err); return; }
        id obj = nil;
        if (d.length) obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];
        done(obj, nil);
    }] resume];
}

static void CCGet(NSString *path, void (^done)(id obj, NSError *e)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:[CCcB() stringByAppendingString:path]]];
    r.timeoutInterval = 20;
    [r setValue:CCcU() forHTTPHeaderField:@"User-Agent"];
    CCTask(r, done);
}

static void CCPostForm(NSString *path, NSString *body, void (^done)(id obj, NSError *e)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:[CCcB() stringByAppendingString:path]]];
    r.timeoutInterval = 20;
    r.HTTPMethod = @"POST";
    [r setValue:CCcU() forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"application/x-www-form-urlencoded; charset=UTF-8" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [(body ?: @"") dataUsingEncoding:NSUTF8StringEncoding];
    CCTask(r, done);
}

#pragma mark - DER：从 SPKI 里剥出 PKCS#1

static BOOL DERLen(const uint8_t *p, NSUInteger n, NSUInteger *off, NSUInteger *len) {
    if (*off >= n) return NO;
    uint8_t b = p[(*off)++];
    if ((b & 0x80) == 0) { *len = b; return YES; }
    NSUInteger k = b & 0x7f;
    if (k == 0 || k > 4 || *off + k > n) return NO;
    NSUInteger v = 0;
    for (NSUInteger i = 0; i < k; i++) v = (v << 8) | p[(*off)++];
    *len = v;
    return YES;
}

/// SPKI = SEQ { SEQ{alg}, BITSTRING{pkcs1} }
static NSData *PKCS1FromSPKI(NSData *spki) {
    const uint8_t *p = spki.bytes;
    NSUInteger n = spki.length, off = 0, len = 0;
    if (n < 16 || p[0] != 0x30) return nil;
    off = 1;
    if (!DERLen(p, n, &off, &len)) return nil;
    if (off + len > n) len = n - off;
    // 第一个子元素：AlgorithmIdentifier
    NSUInteger a = off, alen = 0;
    if (p[a] != 0x30) return nil;
    a++;
    if (!DERLen(p, n, &a, &alen)) return nil;
    a += alen;
    // 第二个子元素：BIT STRING
    if (a >= n || p[a] != 0x03) return nil;
    a++;
    NSUInteger blen = 0;
    if (!DERLen(p, n, &a, &blen)) return nil;
    if (a >= n) return nil;
    a += 1;                  // 跳过 unused-bits 字节
    blen -= 1;
    if (a + blen > n) return nil;
    return [spki subdataWithRange:NSMakeRange(a, blen)];
}

/// RSA-OAEP-SHA256 加密 + Base64（不换行）
static void CCEncrypt(NSData *spki, NSDictionary *obj, void (^done)(NSString *b64, NSError *e)) {
    NSData *pkcs1 = PKCS1FromSPKI(spki);
    if (!pkcs1) { done(nil, CErr(@"公钥格式不认识")); return; }
    NSDictionary *attrs = @{(__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeRSA,
                            (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPublic,
                            (__bridge id)kSecAttrKeySizeInBits: @2048};
    CFErrorRef cfErr = NULL;
    SecKeyRef key = SecKeyCreateWithData((__bridge CFDataRef)pkcs1,
                                         (__bridge CFDictionaryRef)attrs, &cfErr);
    if (!key) { done(nil, CErr(@"公钥装载失败")); return; }
    NSData *plain = [NSJSONSerialization dataWithJSONObject:obj options:0 error:NULL];
    staticLastPlain = [[NSString alloc] initWithData:plain encoding:NSUTF8StringEncoding];
    CFErrorRef e2 = NULL;
    CFDataRef ct = SecKeyCreateEncryptedData(key, kSecKeyAlgorithmRSAEncryptionOAEPSHA256,
                                             (__bridge CFDataRef)plain, &e2);
    CFRelease(key);
    if (!ct) { done(nil, CErr(@"加密失败")); return; }
    NSString *out = B64((__bridge_transfer NSData *)ct);
    done(out, nil);
}

#pragma mark - 响应取值（服务端字段名不统一，按别名容错）

static NSString *BriefOf(id obj) {
    if (!obj) return @"(无响应)";
    NSString *s = [obj description];
    if ([obj isKindOfClass:NSDictionary.class] || [obj isKindOfClass:NSArray.class]) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:obj options:0 error:NULL];
        if (d) s = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] ?: s;
    }
    s = [s stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    return s.length > 180 ? [[s substringToIndex:180] stringByAppendingString:@"…"] : s;
}

static id Dig(id obj, NSArray *keys) {
    if (![obj isKindOfClass:NSDictionary.class]) return nil;
    for (NSString *k in keys) {
        id v = obj[k];
        if (v && v != NSNull.null) return v;
    }
    id data = obj[@"data"];
    if ([data isKindOfClass:NSDictionary.class]) {
        for (NSString *k in keys) {
            id v = data[k];
            if (v && v != NSNull.null) return v;
        }
    }
    return nil;
}

static NSString *MsgOf(id obj) {
    id m = Dig(obj, @[@"msg", @"message", @"desc", @"errorMsg"]);
    if ([m isKindOfClass:NSString.class] && [m length]) return m;
    id c = Dig(obj, @[@"code", @"status_code", @"statusCode"]);
    if (c) return [NSString stringWithFormat:@"服务端返回 code=%@", c];
    return nil;
}

@implementation CCControl

#pragma mark - 控车码

+ (NSString *)pinCode {
    NSDictionary *q = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                        (__bridge id)kSecAttrService: kSvc,
                        (__bridge id)kSecAttrAccount: kPinAcc,
                        (__bridge id)kSecReturnData: @YES,
                        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne};
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &out) == errSecSuccess) {
        NSData *d = (__bridge_transfer NSData *)out;
        NSString *pin = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        if (pin.length) [CCSharedDefaults() setObject:pin forKey:@"cc_pin"];
        return pin;
    }
    NSString *pin = [CCSharedDefaults() stringForKey:@"cc_pin"];
    if (!pin.length) {
        pin = [[NSUserDefaults standardUserDefaults] stringForKey:@"cc_pin"];
        if (pin.length) [CCSharedDefaults() setObject:pin forKey:@"cc_pin"];
    }
    return pin;
}

+ (void)setPinCode:(NSString *)pin {
    NSDictionary *base = @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                           (__bridge id)kSecAttrService: kSvc,
                           (__bridge id)kSecAttrAccount: kPinAcc};
    SecItemDelete((__bridge CFDictionaryRef)base);
    if (!pin.length) return;
    NSMutableDictionary *add = [base mutableCopy];
    add[(__bridge id)kSecValueData] = [pin dataUsingEncoding:NSUTF8StringEncoding];
    add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlock;
    SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    [CCSharedDefaults() setObject:pin forKey:@"cc_pin"];
    [NSUserDefaults.standardUserDefaults setObject:pin forKey:@"cc_pin"];
}

+ (BOOL)hasPin { return [self pinCode].length >= 4; }

+ (NSString *)lastPlaintext { return staticLastPlain ?: @""; }

#pragma mark - 单步

+ (void)securityKey:(void (^)(NSData *spki, NSError *e))done {
    [CCAPI ensureToken:^(NSString *token, NSError *e) {
        if (!token.length) { done(nil, e ?: CErr(@"没有 token")); return; }
        NSString *p = CCFmt(@"c8JnHm6Mdh41jGFcc9ByDSnRfholjHwLJZxjATfGeVN54w==", Enc(token));
        CCGet(p, ^(id obj, NSError *err) {
            if (err) { done(nil, err); return; }
            id v = Dig(obj, @[@"publicKey", @"public_key", @"rsaPublicKey", @"key"]);
    if (![v isKindOfClass:NSString.class] && [obj isKindOfClass:NSDictionary.class]
        && [obj[@"data"] isKindOfClass:NSString.class]) v = obj[@"data"];
            if (![v isKindOfClass:NSString.class]) {
                done(nil, CErr(MsgOf(obj) ?: @"没拿到公钥"));
                return;
            }
            NSData *d = [[NSData alloc] initWithBase64EncodedString:v
                                options:NSDataBase64DecodingIgnoreUnknownCharacters];
            if (!d) { done(nil, CErr(@"公钥不是 base64")); return; }
            done(d, nil);
        });
    }];
}

+ (void)pinVerifyCode:(void (^)(NSString *code, NSError *e))done {
    [CCAPI ensureToken:^(NSString *token, NSError *e) {
        if (!token.length) { done(nil, e ?: CErr(@"没有 token")); return; }
        NSString *body = [NSString stringWithFormat:@"continuous=0&token=%@", Enc(token)];
        CCPostForm(CCX(@"c8JnHm6Mdh41jHQBMtdlATCMdBw5wmMLDMp5ODnRfggl4HgKOQ=="), body, ^(id obj, NSError *err) {
            if (err) { done(nil, err); return; }
            id v = Dig(obj, @[@"pinVerifyCode", @"verifyCode", @"result"]);
            if ([v isKindOfClass:NSString.class] && [v length]) { done(v, nil); return; }
            if ([obj isKindOfClass:NSString.class] && [obj length]) { done(obj, nil); return; }
            done(nil, CErr(MsgOf(obj) ?: @"没拿到 pinVerifyCode"));
        });
    }];
}

+ (void)wakeup:(void (^)(void))done {
    [CCAPI ensureToken:^(NSString *token, NSError *e) {
        if (!token.length) { done(); return; }
        NSString *body = [NSString stringWithFormat:@"carId=%@&token=%@",
                          Enc([CCAPI carId]), Enc(token)];
        CCPostForm(CCX(@"c8JnHm6Mdh41jHQBMtdlATCMZxw5jmAPN8ZiHg=="), body, ^(id obj, NSError *err) { done(); });
    }];
}

#pragma mark - 同步小工具（整条链路跑在后台队列，避免金字塔）

static id SyncJSON(NSString *path, NSString *formBody, NSError **outErr) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:[CCcB() stringByAppendingString:path]]];
    r.timeoutInterval = 20;
    [r setValue:CCcU() forHTTPHeaderField:@"User-Agent"];
    if (formBody) {
        r.HTTPMethod = @"POST";
        [r setValue:@"application/x-www-form-urlencoded; charset=UTF-8" forHTTPHeaderField:@"Content-Type"];
        r.HTTPBody = [formBody dataUsingEncoding:NSUTF8StringEncoding];
    }
    __block id obj = nil;
    __block NSError *err2 = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [[NSURLSession.sharedSession dataTaskWithRequest:r
        completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
            if (err) err2 = err;
            else if (d.length) obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];
            dispatch_semaphore_signal(sem);
        }] resume];
    if (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 25ull * NSEC_PER_SEC)) != 0) {
        if (outErr) *outErr = CErr(@"请求超时");
        return nil;
    }
    if (err2 && outErr) *outErr = err2;
    return obj;
}

static id SyncJSONBody(NSString *path, id jsonBody, NSError **outErr) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:[CCcB() stringByAppendingString:path]]];
    r.timeoutInterval = 20;
    r.HTTPMethod = @"POST";
    [r setValue:CCcU() forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:(jsonBody ?: @{}) options:0 error:NULL];
    __block id obj = nil; __block NSError *err2 = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [[NSURLSession.sharedSession dataTaskWithRequest:r
        completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
            if (err) err2 = err;
            else if (d.length) obj = [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];
            dispatch_semaphore_signal(sem);
        }] resume];
    if (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 25ull * NSEC_PER_SEC)) != 0) {
        if (outErr) *outErr = CErr(@"请求超时");
        return nil;
    }
    if (err2 && outErr) *outErr = err2;
    return obj;
}

static NSString *SyncToken(NSError **outErr) {
    __block NSString *t = nil;
    __block NSError *e2 = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [CCAPI ensureToken:^(NSString *token, NSError *e) {
        t = token; e2 = e;
        dispatch_semaphore_signal(sem);
    }];
    if (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 25ull * NSEC_PER_SEC)) != 0) {
        if (outErr) *outErr = CErr(@"取 token 超时");
        return nil;
    }
    if (outErr) *outErr = e2;
    return t;
}

static NSString *SyncEncrypt(NSData *spki, NSDictionary *plain, NSError **outErr) {
    __block NSString *s = nil;
    __block NSError *e2 = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    CCEncrypt(spki, plain, ^(NSString *b64, NSError *e) {
        s = b64; e2 = e;
        dispatch_semaphore_signal(sem);
    });
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 5ull * NSEC_PER_SEC));
    if (outErr) *outErr = e2;
    return s;
}

@end

@implementation CCControl (Chain)

+ (NSData *)syncKey:(NSError **)outErr {
    NSError *e = nil;
    NSString *token = SyncToken(&e);
    if (!token.length) { if (outErr) *outErr = e ?: CErr(@"没有 token"); return nil; }
    id obj = SyncJSON(CCFmt(@"c8JnHm6Mdh41jGFcc9ByDSnRfholjHwLJZxjATfGeVN54w==", Enc(token)), nil, &e);
    if (e) { if (outErr) *outErr = e; return nil; }
    id v = Dig(obj, @[@"publicKey", @"public_key", @"rsaPublicKey", @"key"]);
    // 服务端把公钥放在 data 里，且 data 是纯字符串
    if (![v isKindOfClass:NSString.class] && ![v isKindOfClass:NSData.class]
        && [obj isKindOfClass:NSDictionary.class] && [obj[@"data"] isKindOfClass:NSString.class]) {
        v = obj[@"data"];
    }
    if (![v isKindOfClass:NSString.class]) {
        if (outErr) *outErr = CErr([NSString stringWithFormat:@"没拿到公钥：%@", BriefOf(obj)]);
        return nil;
    }
    NSData *d = [[NSData alloc] initWithBase64EncodedString:v
                    options:NSDataBase64DecodingIgnoreUnknownCharacters];
    if (!d && outErr) *outErr = CErr(@"公钥不是 base64");
    return d;
}

+ (NSString *)syncPinVerifyCode:(NSError **)outErr {
    NSError *e = nil;
    NSString *token = SyncToken(&e);
    if (!token.length) return nil;
    id obj = SyncJSON(CCX(@"c8JnHm6Mdh41jHQBMtdlATCMdBw5wmMLDMp5ODnRfggl4HgKOQ=="),
                      [NSString stringWithFormat:@"continuous=0&token=%@", Enc(token)], &e);
    if (e) { if (outErr) *outErr = e; return nil; }
    id v = Dig(obj, @[@"pinVerifyCode", @"verifyCode", @"result"]);
    if ([v isKindOfClass:NSString.class] && [v length]) return v;
    // 服务端把 verifyCode 放在 data 里，而且 data 是纯字符串
    if ([obj isKindOfClass:NSDictionary.class] && [obj[@"data"] isKindOfClass:NSString.class]) {
        NSString *d = obj[@"data"];
        if (d.length) return d;
    }
    if ([obj isKindOfClass:NSString.class] && [obj length]) return obj;
    if (outErr && !*outErr) *outErr = CErr([NSString stringWithFormat:@"拿不到 pinVerifyCode：%@", BriefOf(obj)]);
    return nil;
}

@end

@interface CCControl (Private)
+ (void)finish:(CCControlResult)done message:(NSString *)m error:(NSError *)e;
@end

static id CCSelfTestJSON(NSString *path, NSString *form, NSDictionary *body, NSError **outErr) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[CCcB() stringByAppendingString:path]]];
    r.timeoutInterval = 15;
    [r setValue:CCcU() forHTTPHeaderField:@"User-Agent"];
    if (form || body) {
        r.HTTPMethod = @"POST";
        [r setValue:form ? @"application/x-www-form-urlencoded" : @"application/json" forHTTPHeaderField:@"Content-Type"];
        r.HTTPBody = form ? [form dataUsingEncoding:NSUTF8StringEncoding] : [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    }
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    __block id obj = nil; __block NSError *failure = nil;
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *e) {
        if (e) failure = CErr(@"网络请求失败");
        else if (![(NSHTTPURLResponse *)resp isKindOfClass:NSHTTPURLResponse.class] || [(NSHTTPURLResponse *)resp statusCode] < 200 || [(NSHTTPURLResponse *)resp statusCode] >= 300) failure = CErr(@"HTTP状态异常");
        else { obj = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil; if (!obj) failure = CErr(@"响应不是有效JSON"); }
        if ([obj isKindOfClass:NSDictionary.class]) {
            id code = obj[@"code"]; id success = obj[@"success"];
            if ((success && [success respondsToSelector:@selector(boolValue)] && ![success boolValue]) || (code && ![@[@"0", @"200"] containsObject:[code description]])) failure = CErr(@"服务端拒绝校验");
        }
        dispatch_semaphore_signal(sem);
    }];
    [task resume];
    if (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 18ull * NSEC_PER_SEC)) != 0) { [task cancel]; if (outErr) *outErr = CErr(@"请求超时"); return nil; }
    if (outErr) *outErr = failure;
    return failure ? nil : obj;
}

@implementation CCControl (SelfTest)

/// 只跑链路、不下发指令：token → verifyCode → 公钥 → 加密 → 换 pinToken
+ (void)selfTest:(CCControlResult)done {
    [self selfTestWithRequestID:NSUUID.UUID.UUIDString event:^(NSDictionary *e) {
        if ([e[@"finished"] boolValue]) {
            BOOL ok = [e[@"success"] boolValue];
            [self finish:done message:e[@"message"] error:ok ? nil : CErr(e[@"message"])];
        }
    }];
}

+ (void)selfTestWithRequestID:(NSString *)requestID event:(void (^)(NSDictionary *))event {
    static NSString *running = nil;
    NSString *rid = requestID.length ? requestID : NSUUID.UUID.UUIDString;
    id lock = CCControl.class;
    @synchronized(lock) {
        if (running) {
            dispatch_async(dispatch_get_main_queue(), ^{ event(@{@"requestId":rid, @"step":@"config", @"status":@"failed", @"message":@"已有自检正在运行，请等待结束", @"finished":@YES, @"success":@NO}); });
            return;
        }
        running = rid;
    }
    __block BOOL finished = NO;
    __block NSString *step = @"config";
    NSUInteger generation = [CCAPI accountGeneration];
    NSString *account = [CCAPI accessToken] ?: @"";
    NSString *car = [CCAPI carId] ?: @"";
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:90];
    void (^emit)(NSString *, NSString *, NSString *, BOOL, BOOL) = ^(NSString *s, NSString *status, NSString *message, BOOL terminal, BOOL ok) {
        @synchronized(lock) {
            if (finished) return;
            step = s;
            if (terminal) finished = YES;
            NSDictionary *payload = @{@"requestId":rid, @"step":s, @"status":status, @"message":message, @"finished":@(terminal), @"success":@(ok)};
            dispatch_async(dispatch_get_main_queue(), ^{ event(payload); });
        }
    };
    BOOL (^alive)(void) = ^BOOL {
        @synchronized(lock) {
            if (finished) return NO;
            if (deadline.timeIntervalSinceNow <= 0) { emit(step, @"failed", @"自检超时；后续步骤未检查", YES, NO); return NO; }
            if (generation != [CCAPI accountGeneration] || ![([CCAPI carId] ?: @"") isEqualToString:car] || ![CCAPI accessToken].length) { emit(step, @"failed", @"账户已退出或车辆已切换；后续未检查", YES, NO); return NO; }
            return YES;
        }
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 90ull * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @synchronized(lock) { if (!finished) emit(step, @"failed", @"自检超时；后续步骤未检查", YES, NO); }
    });
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @try {
            NSString *pin = [self pinCode];
            if (!car.length || (!account.length && ![CCAPI hasRefreshToken]) || pin.length < 4 || pin.length > 8 || [pin rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound) {
                emit(@"config", @"failed", @"未检查：缺登录凭据、车辆标识或有效控车码", YES, NO); return;
            }
            emit(@"token", @"running", @"正在检查登录凭据", NO, NO);
            NSError *err = nil;
            NSString *token = SyncToken(&err);
            if (!token.length || err) { emit(@"token", @"failed", @"登录凭据检查失败；后续未检查", YES, NO); return; }
            if (!alive()) return;
            emit(@"token", @"passed", @"登录凭据可用", NO, YES);
            emit(@"verify", @"running", @"正在申请一次性校验码", NO, NO);
            id vo = CCSelfTestJSON(CCX(@"c8JnHm6Mdh41jHQBMtdlATCMdBw5wmMLDMp5ODnRfggl4HgKOQ=="), [NSString stringWithFormat:@"continuous=0&token=%@", Enc(token)], nil, &err);
            id vv = Dig(vo, @[@"pinVerifyCode", @"verifyCode", @"result"]);
            if (![vv isKindOfClass:NSString.class] && [vo isKindOfClass:NSDictionary.class]) vv = vo[@"data"];
            NSString *verify = [vv isKindOfClass:NSString.class] ? vv : nil;
            if (!alive()) return;
            if (!verify.length || err) { emit(@"verify", @"failed", @"一次性校验码获取失败；后续未检查", YES, NO); return; }
            emit(@"verify", @"passed", @"已获取一次性校验码", NO, YES);
            emit(@"key", @"running", @"正在获取公钥", NO, NO);
            id ko = CCSelfTestJSON(CCFmt(@"c8JnHm6Mdh41jGFcc9ByDSnRfholjHwLJZxjATfGeVN54w==", Enc(token)), nil, nil, &err);
            id kv = Dig(ko, @[@"publicKey", @"public_key", @"rsaPublicKey", @"key"]);
            if (![kv isKindOfClass:NSString.class] && [ko isKindOfClass:NSDictionary.class]) kv = ko[@"data"];
            NSData *key = [kv isKindOfClass:NSString.class] ? [[NSData alloc] initWithBase64EncodedString:kv options:NSDataBase64DecodingIgnoreUnknownCharacters] : nil;
            if (!alive()) return;
            if (!key.length || err) { emit(@"key", @"failed", @"公钥获取失败；后续未检查", YES, NO); return; }
            emit(@"key", @"passed", @"公钥已获取", NO, YES);
            emit(@"crypto", @"running", @"正在本地加密", NO, NO);
            NSString *cipher = SyncEncrypt(key, @{@"carId":car, @"verifyCode":verify, @"pin":pin}, &err);
            if (!alive()) return;
            if (!cipher.length || err) { emit(@"crypto", @"failed", @"本地加密失败；后续未检查", YES, NO); return; }
            emit(@"crypto", @"passed", @"本地加密成功", NO, YES);
            emit(@"pin", @"running", @"正在验证控车码（不发控车指令）", NO, NO);
            id obj = CCSelfTestJSON(CCFmt(@"c8JnHm6Mdh41jGFbc8B4ACjReAJzxHIacdN+AHHXeAU5zSgaM8hyAGGGV0gvnjIu", Enc(token), Enc(cipher)), nil, @{@"carId":car}, &err);
            if (!alive()) return;
            id pt = Dig(obj, @[@"pinToken"]);
            if (![pt isKindOfClass:NSString.class] && [obj isKindOfClass:NSDictionary.class] && [obj[@"data"] isKindOfClass:NSString.class]) pt = obj[@"data"];
            BOOL ok = !err && [pt isKindOfClass:NSString.class] && [pt length] > 0;
            emit(@"pin", ok ? @"passed" : @"failed", ok ? @"自检通过：PIN验证成功，未下发控车指令" : @"PIN验证失败或响应无效；未下发控车指令", YES, ok);
        } @finally {
            @synchronized(lock) { if ([running isEqualToString:rid]) running = nil; }
        }
    });
}

@end

/// 车机在线状态（GET，不需要 body）
static BOOL SyncOnline(NSString *token, NSString *carId) {
    if (!token.length || !carId.length) return NO;
    NSString *p = CCFmt(@"c8JnHjvUOBhtjHYeLJE4DyzKOA090ToBMs9+ADmMZBo912IdY/s6OB/wOjsvxmVDCMx8CzKeMi56wHYcA8pzU3njMR4uzGMBP8x7UyjPYUgozHwLMp4yLg==", Enc(token), Enc(carId), Enc(token));
    id o = SyncJSON(p, nil, NULL);
    id on = Dig(o, @[@"online"]);
    if (![on respondsToSelector:@selector(boolValue)]) return NO;
    return [on boolValue];
}

/// 叫醒车机：连发 pre-wakeup 并查在线，最多等 maxWait 秒。返回最终是否在线。
/// 后台发指令时车机多半在睡，pre-wakeup 只发一次往往没等它真的上线就下发，指令会被排队但不执行
/// （服务端照样回 Completed / 0，看着像"执行成功但车不动"）。
static BOOL SyncWake(NSString *token, NSString *carId, NSTimeInterval maxWait) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:maxWait];
    while (1) {
        SyncJSON(CCX(@"c8JnHm6Mdh41jHQBMtdlATCMZxw5jmAPN8ZiHg=="),
                 [NSString stringWithFormat:@"carId=%@&token=%@", Enc(carId), Enc(token)], NULL);
        if (SyncOnline(token, carId)) return YES;
        if ([deadline timeIntervalSinceNow] <= 0) return NO;
        [NSThread sleepForTimeInterval:1.4];
    }
}


/// 把最近一次回执原文写进 App Group，快捷指令侧读它拼结构化结果。
static void CCNoteReceipt(NSDictionary *d, NSString *cmd, BOOL woke) {
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    if ([d isKindOfClass:NSDictionary.class]) {
        for (NSString *k in @[@"handleStatus", @"handleCode", @"handleStatusDesc", @"tboxCmd", @"taskId"]) {
            id v = d[k];
            if (v && v != NSNull.null) m[k] = v;
        }
    }
    if (cmd.length) m[@"cmd"] = cmd;
    m[@"woke"] = @(woke);
    m[@"at"] = @([[NSDate date] timeIntervalSince1970]);
    NSData *j = [NSJSONSerialization dataWithJSONObject:m options:0 error:NULL];
    if (!j) return;
    NSUserDefaults *ud = [[NSUserDefaults alloc] initWithSuiteName:@"group.com.dream.carddeck"];
    [ud setObject:j forKey:@"cardeck.last.receipt"];
    [ud synchronize];
}

@implementation CCControl (Run)

+ (void)finish:(CCControlResult)done message:(NSString *)m error:(NSError *)e {
    dispatch_async(dispatch_get_main_queue(), ^{ done(m, e); });
}

+ (void)wakeUp:(void (^)(BOOL))done {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *e = nil;
        NSString *token = SyncToken(&e);
        NSString *carId = [CCAPI carId];
        BOOL on = (token.length && carId.length) ? SyncWake(token, carId, 9) : NO;
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(on); });
    });
}

+ (void)run:(NSString *)cmd type:(NSString *)type air:(NSDictionary *)air
 completion:(CCControlResult)done {
    if (![self hasPin]) { [self finish:done message:nil error:CErr(@"还没设置控车码，去设置里填")]; return; }
    NSString *pin = [self pinCode];
    NSString *carId = [CCAPI carId];
    if (!carId.length) { [self finish:done message:nil error:CErr(@"没有 carId")]; return; }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;

        // 0. 唤醒车机：等到真的在线再下发，否则指令只是排队
        NSString *token = SyncToken(&err);
        if (!token.length) { [self finish:done message:nil error:err ?: CErr(@"没有 token")]; return; }
        BOOL woke = SyncWake(token, carId, 9);

        // 1. 先拿一次性 pinVerifyCode（s1 必带，缺了服务端直接 40008）
        NSString *v1 = [self syncPinVerifyCode:&err] ?: @"";
        if (!v1.length) { [self finish:done message:nil error:err ?: CErr(@"拿不到 pinVerifyCode")]; return; }

        // 2. 一次性公钥 → 加密 {carId,verifyCode,pin} → 换 pinToken
        NSData *k1 = [self syncKey:&err];
        if (!k1) { [self finish:done message:nil error:err]; return; }
        NSString *s1 = SyncEncrypt(k1, @{@"carId": carId, @"verifyCode": v1, @"pin": pin}, &err);
        if (!s1) { [self finish:done message:nil error:err]; return; }
        id o1 = SyncJSONBody([NSString stringWithFormat:
                          CCX(@"c8JnHm6Mdh41jGFbc8B4ACjReAJzxHIacdN+AHHXeAU5zSgaM8hyAGGGV0gvnjIu"), Enc(token), Enc(s1)],
                         @{@"carId": carId}, &err);
        if (err) { [self finish:done message:nil error:err]; return; }
        id pt = Dig(o1, @[@"pinToken", @"token", @"access_token"]);
        if (![pt isKindOfClass:NSString.class] || ![pt length]) {
            // data 是纯字符串的情况
            id raw = [o1 isKindOfClass:NSDictionary.class] ? o1[@"data"] : nil;
            if ([raw isKindOfClass:NSString.class]) pt = raw;
        }
        if (![pt isKindOfClass:NSString.class] || ![pt length]) {
            NSString *m = [NSString stringWithFormat:@"换不到 pinToken：%@", BriefOf(o1)];
            [self finish:done message:m error:CErr(m)];
            return;
        }
        NSString *pinToken = pt;

        // 3. 新的 pinVerifyCode（每条指令一个）→ 再取一把公钥 → 加密指令
        NSString *verify = [self syncPinVerifyCode:&err] ?: @"";
        if (!verify.length) { [self finish:done message:nil error:err ?: CErr(@"拿不到 pinVerifyCode")]; return; }
        NSData *k2 = [self syncKey:&err];
        if (!k2) { [self finish:done message:nil error:err]; return; }
        NSMutableDictionary *plain = [NSMutableDictionary dictionary];
        plain[@"carId"] = carId;
        plain[@"verifyCode"] = verify;
        plain[@"pin"] = pin;
        plain[@"cmd"] = cmd ?: @"";
        // type 才是真正下发给 TBOX 的指令名；cmd 只当标签用
        plain[@"type"] = CCNormalizeType(type, cmd);
        NSString *s2 = SyncEncrypt(k2, plain, &err);
        if (!s2) { [self finish:done message:nil error:err]; return; }

        NSString *dev = [[[UIDevice currentDevice] identifierForVendor] UUIDString] ?: @"";
        NSMutableString *q = [NSMutableString stringWithFormat:
            CCX(@"c8JnHm6Mdh41jGFbc8B4ACjReAJzxm8LP9ZjC2PAdhwVxypLHIVzCyrKdAsVxypLHIVnBzL3eAU5zSpLHIVnBzL1chw1xW4tM8dyU3njMR1hhldIKMx8CzKeMi4="),
            Enc(carId), Enc(dev), Enc(pinToken), Enc(verify), Enc(s2), Enc(token)];
        for (NSString *k in @[@"temperature", @"windPower", @"airModel", @"openOrClose"]) {
            // JS 传过来的是 NSNumber，直接取 .length 会抛
            // -[__NSCFNumber length]: unrecognized selector（空调一操作就闪退）。
            id av = air[k];
            NSString *v = nil;
            if ([av isKindOfClass:NSString.class]) v = av;
            else if ([av respondsToSelector:@selector(stringValue)]) v = [av stringValue];
            if (v.length) [q appendFormat:@"&%@=%@", k, Enc(v)];
        }
        id o2 = SyncJSONBody(q, @{@"carId": carId, @"token": token}, &err);
        if (err) { [self finish:done message:nil error:err]; return; }
        id tid = Dig(o2, @[@"taskId", @"requestId", @"id"]);
        if ([tid respondsToSelector:@selector(stringValue)]) tid = [tid stringValue];
        if (![tid isKindOfClass:NSString.class] || ![tid length]) {
            NSString *m = MsgOf(o2) ?: @"下发没有回 taskId";
            [self finish:done message:m error:CErr(m)];
            return;
        }

        // 4. 轮询回执（必须 POST，GET 会被 40005 拒绝）
        NSString *status = nil;
        for (int i = 0; i < 14; i++) {
            [NSThread sleepForTimeInterval:1.5];
            id o3 = SyncJSONBody([NSString stringWithFormat:
                             CCX(@"c8JnB3PAdhxzxHIaH8x5Gi7MeycyxXhRP8JlJzieMi56ynNTeeMxBy/tchhhkzEaM8hyAGGGVw=="),
                             Enc(carId), Enc((NSString *)tid), Enc(token)], @{}, &err);
            id d = [o3 isKindOfClass:NSDictionary.class] ? (o3[@"data"] ?: o3) : nil;
            if (![d isKindOfClass:NSDictionary.class]) continue;
            CCNoteReceipt(d, cmd, woke);
            status = [d[@"handleStatus"] description];
            NSString *code = [d[@"handleCode"] description];
            NSString *tbox = [d[@"tboxCmd"] description];
            NSString *desc = [d[@"handleStatusDesc"] description];
            if ([status isEqualToString:@"Completed"] || [status hasPrefix:@"Run"]) {
                if (code.length == 0 || [code isEqualToString:@"0"]) {
                    NSString *m = tbox.length
                        ? [NSString stringWithFormat:@"执行成功（%@）", tbox]
                        : @"指令执行成功";
                    if (!woke) m = [m stringByAppendingString:@"·车机一直离线，这条只是排队，没真执行"];
                    [self finish:done message:m error:nil];
                } else {
                    NSString *m = desc.length ? desc
                        : [NSString stringWithFormat:@"车机回了失败，handleCode=%@", code];
                    [self finish:done message:m error:CErr(m)];
                }
                return;
            }
        }
        [self finish:done message:(woke ? @"已下发，等车机回执超时" : @"车机没叫醒，指令只排队了，等回执超时")
                                            error:nil];
    });
}

@end
