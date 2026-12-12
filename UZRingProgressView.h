//
//  UZRingProgressView.h
//  UNI-Z 车况监测
//
//  环形进度控件（Gauge / Ring Progress）。
//  用于展示电量、SOH 等 0-100 百分比指标。
//  实现要点：CAShapeLayer + UIBezierPath，通过 strokeEnd 属性驱动动画，
//  避免 drawRect: 重绘带来的离屏渲染开销。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

IB_DESIGNABLE
@interface UZRingProgressView : UIView

/// 进度值 0.0 - 1.0。设置时可选动画。
@property (nonatomic, assign) CGFloat progress;

/// 描边颜色（进度部分）。默认品牌绿。
@property (nonatomic, strong) UIColor *progressColor;
/// 轨道颜色（底色）。默认 fillMuted。
@property (nonatomic, strong) UIColor *trackColor;
/// 线宽，默认 11pt。
@property (nonatomic, assign) CGFloat lineWidth;

/// 带动画设置进度。duration 默认 1.4s，使用 ease-out-expo 计时函数。
- (void)setProgress:(CGFloat)progress animated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
