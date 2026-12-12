//
//  UZDesignTokens.m
//

#import "UZDesignTokens.h"
#import "UZTheme.h"

/// 前置声明：C 函数在首次调用点之前必须可见（Objective-C 沿用 C 的声明规则）。
static UIColor *UZColorFromHex(NSString *hex);

@implementation UZColorToken

// 中性色为冷调灰白（色相≈240°，极低饱和），与默认紫色品牌色同一色温；
// 品牌色不写死，全部走 UZTheme，切换主题后全应用即时换色。

+ (UIColor *)brand      { return [UZTheme brand]; }
+ (UIColor *)brandDeep  { return [UZTheme brandDeep]; }
+ (UIColor *)brandSoft  { return [UZTheme brandSoft]; }

+ (UIColor *)accentViolet { return [UZTheme brand]; }
+ (UIColor *)ok         { return UZColorFromHex(@"#1F9D6B"); }
+ (UIColor *)warn       { return UZColorFromHex(@"#C4791F"); }
+ (UIColor *)danger     { return UZColorFromHex(@"#CC3B3B"); }

+ (UIColor *)background { return UZColorFromHex(@"#F5F1E7"); }
+ (UIColor *)surface    { return [UIColor whiteColor]; }
+ (UIColor *)separator  { return UZColorFromHex(@"#E5DED2"); }
+ (UIColor *)fillMuted  { return UZColorFromHex(@"#EFEADF"); }

+ (UIColor *)textPrimary   { return UZColorFromHex(@"#17141F"); }
+ (UIColor *)textSecondary { return UZColorFromHex(@"#5E584E"); }
+ (UIColor *)textTertiary  { return UZColorFromHex(@"#918A7D"); }

@end

@implementation UZFontToken

+ (UIFont *)metricNumber:(CGFloat)size weight:(UIFontWeight)weight {
    // 指标数字统一等宽，刷新时数字不跳动。
    return [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
}

+ (UIFont *)body:(CGFloat)size weight:(UIFontWeight)weight {
    // 系统中文栈：PingFang SC 由系统自动匹配。
    return [UIFont systemFontOfSize:size weight:weight];
}

+ (UIFont *)caption:(CGFloat)size {
    return [UIFont systemFontOfSize:size weight:UIFontWeightRegular];
}

@end

#pragma mark - 工具函数（Hex → UIColor）

static UIColor *UZColorFromHex(NSString *hex) {
    NSString *clean = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (clean.length != 6) {
        return [UIColor clearColor];
    }
    unsigned int value = 0;
    [[NSScanner scannerWithString:clean] scanHexInt:&value];
    CGFloat r = ((value >> 16) & 0xFF) / 255.0;
    CGFloat g = ((value >> 8)  & 0xFF) / 255.0;
    CGFloat b = ( value        & 0xFF) / 255.0;
    return [UIColor colorWithRed:r green:g blue:b alpha:1.0];
}
