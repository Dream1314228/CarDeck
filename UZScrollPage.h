#import <UIKit/UIKit.h>
#import "UZVehicleStatus.h"

NS_ASSUME_NONNULL_BEGIN

/// 四个页面共用的骨架：竖向滚动 + 卡片栈 + 监听 UZStore 更新。
/// 子类只实现 rebuild（清空后按需追加卡片）。
@interface UZScrollPage : UIViewController <UIScrollViewDelegate>

@property (nonatomic, strong, readonly) UIScrollView *scrollView;
@property (nonatomic, strong, readonly) UIStackView *stack;

/// 当前展示用的快照：优先仓库里的实时数据，其次 init 传入的兜底数据。
@property (nonatomic, strong, readonly, nullable) UZVehicleStatus *status;

/// 无数据时在栈里放一张提示卡（各页共用）
- (void)addEmptyCardWithText:(NSString *)text;
/// 依次上浮淡入；系统开启「减弱动态效果」时直接显示
- (void)playEntranceAnimation;
/// 登记需要「进屏才播」的图表视图（滚动到可见区播一次，切页回来再播一次）
- (void)registerAnimatable:(UIView *)view;
/// 子类覆盖：重建卡片内容
- (void)rebuild;

/// 首刷前的兜底快照（可空）
@property (nonatomic, strong, nullable) UZVehicleStatus *fallbackStatus;

@end

NS_ASSUME_NONNULL_END
