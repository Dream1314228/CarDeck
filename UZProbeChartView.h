#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 电池温度探针柱状图：215（或超范围）视为无效，不画柱，只留空位。
@interface UZProbeChartView : UIView

@property (nonatomic, copy) NSArray<NSNumber *> *probes;
@property (nonatomic, assign) NSInteger declaredCount;
/// 全部探针值（含无效）里实际参与统计的个数与极值，供外部写说明
@property (nonatomic, readonly) NSInteger validCount;
@property (nonatomic, readonly) double minTemp;
@property (nonatomic, readonly) double maxTemp;

- (void)configureWithProbes:(NSArray<NSNumber *> *)probes declared:(NSInteger)declared;
@end

NS_ASSUME_NONNULL_END
