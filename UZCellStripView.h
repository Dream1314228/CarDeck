#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 单体电压偏差条带：每节一根短柱，从中线向上=高于均值、向下=低于均值。
/// 一眼看出哪几节在拖后腿，比折线更适合看 112 节的整体分布。
@interface UZCellStripView : UIView

@property (nonatomic, readonly) NSInteger worstIndex;   ///< 偏差最大的一节（1-based）
@property (nonatomic, readonly) double worstMv;         ///< 该节偏差（mV，带符号）
- (void)configureWithCells:(NSArray<NSNumber *> *)cells;
@end

NS_ASSUME_NONNULL_END
