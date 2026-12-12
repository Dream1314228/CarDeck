//
//  UZBlocks.h
//  密集信息布局的原子组件。
//  与 UZWidgets 的「大卡片」区分：这里是扁平面板、细分割线、格栅、行表，
//  适合一屏并列多个读数，不产生层叠阴影与空白浪费。
//

#import <UIKit/UIKit.h>
#import "UZDesignTokens.h"

NS_ASSUME_NONNULL_BEGIN

/// 扁平面板：白底、14 圆角、1px 细边、无阴影
UIView *UZPanel(void);
/// 横向分割线（0.5pt）
UIView *UZHairline(void);
/// 纵向分割线（0.5pt）
UIView *UZHairlineV(void);
/// 小号标签：10.5pt / 600 / 字距 0.4，三级色
UILabel *UZMicro(NSString *text);
/// 普通文本
UILabel *UZTxt(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color);
/// 等宽数字
UILabel *UZNum(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color);
/// 固定尺寸的 SF Symbol 视图
UIImageView *UZSymbol(NSString *symbol, UIColor *tint, CGFloat size);
/// 圆形图标底
UIView *UZIconWell(NSString *symbol, UIColor *tint, CGFloat size);
/// 胶囊标签（状态用）；on=NO 时灰底
UIView *UZChip(NSString *text, BOOL on, UIColor *_Nullable tint);
/// 圆点
UIView *UZDot(UIColor *color, CGFloat d);

/// 指标格：key 上、数值下、可选脚注
@interface UZStat : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *value;
@property (nonatomic, copy, nullable) NSString *unit;
@property (nonatomic, copy, nullable) NSString *foot;
@property (nonatomic, strong, nullable) UIColor *tint;
+ (instancetype)key:(NSString *)key value:(NSString *)value unit:(nullable NSString *)unit
               foot:(nullable NSString *)foot tint:(nullable UIColor *)tint;
@end

/// 指标格栅：白面板 + 内部细线，cols 列等宽，cellH 固定
UIView *UZStatGrid(NSArray<UZStat *> *items, NSInteger cols, CGFloat cellH);

/// 键值行表：rows 元素为 @[key, value, tint?]，行高固定，行间细线
UIView *UZRowTable(NSArray<NSArray *> *rows, CGFloat rowH);

/// 段标题行：左侧小字，右侧补充说明（可为空）
UIView *UZSectionHead(NSString *title, NSString *_Nullable right);

/// 两段式比例条（油 / 电），height 8
UIView *UZSplitBar(NSArray<NSNumber *> *values, NSArray<UIColor *> *colors, CGFloat height);

#pragma mark - 页面骨架

/// 统一页骨架：底色 wash + 滚动 + 竖向栈；监听主题与数据通知后重绘。
@interface UZBoard : UIViewController

@property (nonatomic, strong, readonly) UIScrollView *scroll;
@property (nonatomic, strong, readonly) UIStackView *stack;

/// 子类重写：自行清空 stack 后重建
- (void)rebuild;
/// 清空
- (void)reset;
/// 标题（27pt）+ 右侧元信息
- (void)headerTitle:(NSString *)title meta:(nullable NSString *)meta;
/// 等宽横排
- (UIStackView *)rowOf:(NSArray<UIView *> *)views spacing:(CGFloat)spacing;
/// 面板 + 固定高
- (void)addPanel:(UIView *)panel height:(CGFloat)height;
/// 通知（主题/数据）到达时的钩子，默认 rebuild
- (void)onExternalChange;

@end

NS_ASSUME_NONNULL_END
