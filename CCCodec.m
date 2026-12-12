#import "CCCodec.h"

static const unsigned char kCCKey[4] = {0x5C, 0xA3, 0x17, 0x6E};

NSString *CCDec(NSString *cipher) {
    if (![cipher isKindOfClass:NSString.class] || cipher.length == 0) return @"";
    static NSMutableDictionary<NSString *, NSString *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });
    @synchronized (cache) {
        NSString *hit = cache[cipher];
        if (hit) return hit;
        NSData *raw = [[NSData alloc] initWithBase64EncodedString:cipher options:0];
        if (raw.length == 0) return @"";
        NSMutableData *out = [NSMutableData dataWithLength:raw.length];
        const unsigned char *in = (const unsigned char *)raw.bytes;
        unsigned char *dst = (unsigned char *)out.mutableBytes;
        for (NSUInteger i = 0; i < raw.length; i++) dst[i] = (unsigned char)(in[i] ^ kCCKey[i & 3]);
        NSString *plain = [[NSString alloc] initWithData:out encoding:NSUTF8StringEncoding];
        if (!plain) plain = @"";
        cache[cipher] = plain;
        return plain;
    }
}

NSString *CCFmt(NSString *cipher, ...) {
    NSString *tpl = CCDec(cipher);
    if (tpl.length == 0) return @"";
    va_list ap;
    va_start(ap, cipher);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wformat-nonliteral"
    NSString *s = [[NSString alloc] initWithFormat:tpl arguments:ap];
#pragma clang diagnostic pop
    va_end(ap);
    return s ?: @"";
}
