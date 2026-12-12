//
//  UZTheme.h
//  主题色系统：可切换品牌色，默认星紫。
//  颜色在运行时派生（主色 / 深色 / 浅底 / 渐变），切换后广播通知，各页重绘。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const UZThemeDidChangeNotification;

@interface UZThemePreset : NSObject
@property (nonatomic, copy) NSString *ident;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) UIColor *color;
+ (instancetype)ident:(NSString *)ident name:(NSString *)name hex:(NSString *)hex;
@end

@interface UZTheme : NSObject

+ (instancetype)shared;

/// 可选主题（按产品顺序）
+ (NSArray<UZThemePreset *> *)presets;
/// 当前主题 id，默认 violet
+ (NSString *)themeId;
/// 切换并持久化；同一 id 不重复广播
+ (void)select:(NSString *)ident;

+ (UIColor *)brand;
+ (UIColor *)brandDeep;
+ (UIColor *)brandSoft;
/// 品牌色上的文字色
+ (UIColor *)onBrand;
+ (UIColor *)gradTop;
+ (UIColor *)gradBottom;

+ (UIColor *)colorFromHex:(NSString *)hex;
/// 亮度混合：t=0 原色，t=1 白色
+ (UIColor *)mix:(UIColor *)c white:(CGFloat)t;

@end

NS_ASSUME_NONNULL_END
