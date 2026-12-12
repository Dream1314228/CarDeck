//
//  UZVoltageChartView.h
//  UNI-Z 车况监测
//
//  动力电池单体电压折线图（Sparkline / Line Chart）。
//  绘制方式：Core Graphics（Quartz 2D）在 drawRect: 中直接绘制，
//  相比 UIView 拼装更适合连续折线与渐变填充，且无额外视图层级开销。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface UZVoltageChartConfig : NSObject
/// 单体电压数组（V），长度通常 112。
@property (nonatomic, copy) NSArray<NSNumber *> *voltages;
/// 离群节序号（1-based），0 表示无离群。
@property (nonatomic, assign) NSInteger outlierIndex;
/// Y 轴范围，默认 3.075 ~ 3.225 V。
@property (nonatomic, assign) double yMin;
@property (nonatomic, assign) double yMax;
@end

@interface UZVoltageChartView : UIView

/// 传入配置并触发重绘。内部将做数据钳制与坐标归一化。
- (void)configure:(UZVoltageChartConfig *)config;

@end

NS_ASSUME_NONNULL_END
