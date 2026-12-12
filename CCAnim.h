#import <UIKit/UIKit.h>

/// 一次性进屏动画驱动器：ease-out 三次曲线，0.6s，减动态效果时直接给终值
@interface CCAnimator : NSObject
+ (instancetype)startWithDuration:(double)duration onTick:(void (^)(double t))tick;
@end
