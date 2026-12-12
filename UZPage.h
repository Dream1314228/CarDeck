#import <UIKit/UIKit.h>

/// 确定性页面骨架：渐变底 + 滚动 + 固定间距的竖向栈，不做进场动画（避免卡片错位）。
/// 隐藏系统导航栏，页内自绘大标题，和设计稿一致。
@interface UZPage : UIViewController

@property (nonatomic, strong, readonly) UIScrollView *scroll;
@property (nonatomic, strong, readonly) UIStackView *stack;

/// 子类覆盖：清空并重建 stack
- (void)rebuild;
/// 大标题 + 副标题
- (void)addHeader:(NSString *)title subtitle:(NSString *)subtitle;
/// 分组标题（位于卡片外）
- (void)addGroupTitle:(NSString *)text topGap:(CGFloat)gap;
/// 两列等宽网格：每行 2 个，最后一个独占时会自动拉满
- (UIStackView *)rowOf:(NSArray<UIView *> *)views;

@end
