//
//  UZDesignTokens.h
//  UNI-Z 车况监测
//
//  设计令牌（Design Tokens）：将颜色、字体、间距、圆角等视觉常量集中管理，
//  是设计系统与代码之间的单一数据源（Single Source of Truth）。
//  语义化命名而非字面值命名，便于统一换肤与深色模式适配。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#pragma mark - 颜色令牌（Color Tokens）

/// 设计令牌集合，全部为类方法，无实例状态。
@interface UZColorToken : NSObject

/// 品牌主色：深松绿。用于主 CTA、选中态、图表主序列。
+ (UIColor *)brand;
/// 品牌深色。用于强调文字与进度条终点。
+ (UIColor *)brandDeep;
/// 品牌浅色背景。用于选中态底色。
+ (UIColor *)brandSoft;

/// 电量强调色：紫（对应 12V/电量监测）。
+ (UIColor *)accentViolet;
/// 语义色 - 正常/在线。
+ (UIColor *)ok;
/// 语义色 - 需关注（琥珀/偏低）。
+ (UIColor *)warn;
/// 语义色 - 告警（红）。
+ (UIColor *)danger;

/// 页面背景：暖白（中性色带轻微暖色相，避免纯白的生硬感）。
+ (UIColor *)background;
/// 卡片表面色。
+ (UIColor *)surface;
/// 分割线 / 描边。
+ (UIColor *)separator;
/// 弱化填充（进度条轨道、图例底色）。
+ (UIColor *)fillMuted;

/// 文字层级：主 / 次 / 三级。三级文字仍需满足 WCAG AA 4.5:1（正文）。
+ (UIColor *)textPrimary;
+ (UIColor *)textSecondary;
+ (UIColor *)textTertiary;

@end

#pragma mark - 字体令牌（Typography Tokens）

/// 字体令牌。App UI 使用固定字号阶梯（Fixed Scale）而非流式字号，
/// 保证数据型界面在不同容器中的空间可预测性。
@interface UZFontToken : NSObject

/// 大号指标数字（如 460 km / 88%）。使用 Outfit 的等宽数字（tabular figures）。
+ (UIFont *)metricNumber:(CGFloat)size weight:(UIFontWeight)weight;
/// 正文。
+ (UIFont *)body:(CGFloat)size weight:(UIFontWeight)weight;
/// 辅助说明文字。
+ (UIFont *)caption:(CGFloat)size;

@end

#pragma mark - 间距令牌（Spacing Tokens）

/// 4pt 基准间距栅格：4/8/12/16/24/32。
/// 所有 margin/padding 均取自该集合，避免魔法数字（Magic Number）。
typedef NS_ENUM(NSInteger, UZSpacing) {
    UZSpacing1 = 4,
    UZSpacing2 = 8,
    UZSpacing3 = 12,
    UZSpacing4 = 16,
    UZSpacing6 = 24,
    UZSpacing8 = 32,
};

/// 圆角令牌。
typedef NS_ENUM(NSInteger, UZRadius) {
    UZRadiusCard = 22,   // 卡片
    UZRadiusControl = 12,// 控件/徽标
    UZRadiusPill = 16,   // 胶囊按钮
};

NS_ASSUME_NONNULL_END
