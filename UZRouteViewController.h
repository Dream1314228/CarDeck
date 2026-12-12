#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 单条官方行程的轨迹页：起点/终点 + polyline。
@interface UZRouteViewController : UIViewController
- (instancetype)initWithTripId:(NSString *)tripId title:(NSString *)title;
@end

NS_ASSUME_NONNULL_END
