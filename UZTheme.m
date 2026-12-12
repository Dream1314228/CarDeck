#import "UZTheme.h"

NSString *const UZThemeDidChangeNotification = @"UZThemeDidChangeNotification";
static NSString *const kThemeKey = @"uz_theme_id";

@implementation UZThemePreset
+ (instancetype)ident:(NSString *)ident name:(NSString *)name hex:(NSString *)hex {
    UZThemePreset *p = [UZThemePreset new];
    p.ident = ident;
    p.name = name;
    p.color = [UZTheme colorFromHex:hex];
    return p;
}
@end

static CGFloat UZClamp(CGFloat v) { return MIN(1.0, MAX(0.0, v)); }

@implementation UZTheme

+ (instancetype)shared {
    static UZTheme *t; static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [UZTheme new]; });
    return t;
}

+ (NSArray<UZThemePreset *> *)presets {
    static NSArray *list; static dispatch_once_t once;
    dispatch_once(&once, ^{
        list = @[[UZThemePreset ident:@"violet" name:@"星紫" hex:@"#6C4DF6"],
                 [UZThemePreset ident:@"indigo" name:@"电蓝" hex:@"#3757E8"],
                 [UZThemePreset ident:@"teal"   name:@"青瓷" hex:@"#0E9C93"],
                 [UZThemePreset ident:@"green"  name:@"森绿" hex:@"#2F8B57"],
                 [UZThemePreset ident:@"amber"  name:@"熔橙" hex:@"#D97516"],
                 [UZThemePreset ident:@"rose"   name:@"樱玫" hex:@"#D33A72"]];
    });
    return list;
}

+ (NSString *)themeId {
    NSString *v = [NSUserDefaults.standardUserDefaults stringForKey:kThemeKey];
    if (!v.length) return @"violet";
    for (UZThemePreset *p in [self presets]) if ([p.ident isEqualToString:v]) return v;
    return @"violet";
}

+ (void)select:(NSString *)ident {
    if (!ident.length) return;
    if ([[self themeId] isEqualToString:ident]) return;
    [NSUserDefaults.standardUserDefaults setObject:ident forKey:kThemeKey];
    [NSUserDefaults.standardUserDefaults synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:UZThemeDidChangeNotification object:nil];
}

+ (UZThemePreset *)current {
    NSString *ident = [self themeId];
    for (UZThemePreset *p in [self presets]) if ([p.ident isEqualToString:ident]) return p;
    return [self presets].firstObject;
}

+ (UIColor *)brand { return [self current].color; }

+ (UIColor *)brandDeep {
    CGFloat h = 0, s = 0, b = 0, a = 0;
    [[self brand] getHue:&h saturation:&s brightness:&b alpha:&a];
    return [UIColor colorWithHue:h saturation:UZClamp(s * 1.05) brightness:UZClamp(b * 0.70) alpha:1];
}

+ (UIColor *)brandSoft { return [self mix:[self brand] white:0.90]; }

+ (UIColor *)onBrand {
    CGFloat h = 0, s = 0, b = 0, a = 0;
    [[self brand] getHue:&h saturation:&s brightness:&b alpha:&a];
    // 亮黄绿一类高亮低饱和色改用深字
    if (b > 0.85 && s < 0.55) return [self brandDeep];
    return UIColor.whiteColor;
}

+ (UIColor *)gradTop { return [self brand]; }

+ (UIColor *)gradBottom {
    CGFloat h = 0, s = 0, b = 0, a = 0;
    [[self brand] getHue:&h saturation:&s brightness:&b alpha:&a];
    return [UIColor colorWithHue:fmod(h + 0.07, 1.0)
                     saturation:UZClamp(s * 0.88)
                     brightness:UZClamp(b * 1.02)
                          alpha:1];
}

+ (UIColor *)mix:(UIColor *)c white:(CGFloat)t {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) return c;
    return [UIColor colorWithRed:r + (1 - r) * t
                           green:g + (1 - g) * t
                            blue:b + (1 - b) * t
                           alpha:1];
}

+ (UIColor *)colorFromHex:(NSString *)hex {
    NSString *clean = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (clean.length != 6) return UIColor.clearColor;
    unsigned int v = 0;
    [[NSScanner scannerWithString:clean] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1];
}

@end
