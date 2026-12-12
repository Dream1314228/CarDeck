#import <UIKit/UIKit.h>
/// 极简轨迹图：把经纬度点归一化后画折线（无地图底图，只表达形状）
@interface UZTrackView : UIView
@property (nonatomic, copy) NSArray<NSDictionary *> *points;   // @[@{@"lat":..,@"lng":..}]
@end
