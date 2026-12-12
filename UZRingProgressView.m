//
//  UZRingProgressView.m
//

#import "UZRingProgressView.h"
#import "UZDesignTokens.h"

@interface UZRingProgressView ()
/// 轨道图层（静态底层）
@property (nonatomic, strong) CAShapeLayer *trackLayer;
/// 进度图层（动态上层）
@property (nonatomic, strong) CAShapeLayer *progressLayer;
@end

@implementation UZRingProgressView

#pragma mark - 初始化

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) { [self uz_commonInit]; }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) { [self uz_commonInit]; }
    return self;
}

- (void)uz_commonInit {
    _lineWidth = 11.0;
    _progressColor = [UZColorToken brand];
    _trackColor = [UZColorToken fillMuted];

    // layerClass 机制：本视图的主图层即为 CAShapeLayer 的容器，
    // 两个子图层分别承担轨道与进度，绘制交给 GPU 合成。
    _trackLayer = [CAShapeLayer layer];
    _trackLayer.fillColor = [UIColor clearColor].CGColor;
    _trackLayer.strokeColor = _trackColor.CGColor;
    _trackLayer.lineWidth = _lineWidth;
    _trackLayer.lineCap = kCALineCapRound;

    _progressLayer = [CAShapeLayer layer];
    _progressLayer.fillColor = [UIColor clearColor].CGColor;
    _progressLayer.strokeColor = _progressColor.CGColor;
    _progressLayer.lineWidth = _lineWidth;
    _progressLayer.lineCap = kCALineCapRound;
    // strokeStart/strokeEnd 取值 0~1，表示路径描边的起止比例。
    _progressLayer.strokeStart = 0.0;
    _progressLayer.strokeEnd = 0.0;
    // 逆时针旋转 90°，使起点位于 12 点钟方向。
    _progressLayer.transform = CATransform3DMakeRotation(-M_PI_2, 0, 0, 1);

    [self.layer addSublayer:_trackLayer];
    [self.layer addSublayer:_progressLayer];

    // 访问性：将环形视作进度条语义，供 VoiceOver 读出百分比。
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitUpdatesFrequently;
}

#pragma mark - 布局

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat radius = MIN(CGRectGetWidth(bounds), CGRectGetHeight(bounds)) / 2.0 - _lineWidth / 2.0;
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(CGRectGetMidX(bounds),
                                                                          CGRectGetMidY(bounds))
                                                         radius:radius
                                                     startAngle:0
                                                       endAngle:M_PI * 2
                                                      clockwise:YES];
    // frame 变化需同步更新图层路径，否则描边比例与新尺寸不匹配。
    _trackLayer.path = path.CGPath;
    _progressLayer.path = path.CGPath;
    _trackLayer.frame = bounds;
    _progressLayer.frame = bounds;
}

#pragma mark - 进度更新

- (void)setProgress:(CGFloat)progress {
    [self setProgress:progress animated:NO];
}

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated {
    // 归一化并钳制到 [0,1]，防止越界导致 strokeEnd 异常。
    _progress = MIN(MAX(progress, 0.0), 1.0);
    self.accessibilityValue = [NSString stringWithFormat:@"%.0f%%", _progress * 100];

    if (!animated) {
        // 移除进行中的动画，避免隐式动画与显式赋值叠加产生跳变。
        [_progressLayer removeAnimationForKey:@"strokeEnd"];
        _progressLayer.strokeEnd = _progress;
        return;
    }

    // CABasicAnimation：对 strokeEnd  keypath 做属性动画。
    // 使用 CAMediaTimingFunction 的 expo/ease-out 控制点，实现「快出慢收」的指数缓动。
    CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    anim.fromValue = @(_progressLayer.strokeEnd);
    anim.toValue   = @(_progress);
    anim.duration  = 1.4;
    anim.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.16f :1.0f :0.3f :1.0f];
    // fillMode=kCAFillModeForwards + removedOnCompletion=NO 保持终态；
    // 同时更新 modelLayer，保证下次动画 fromValue 取到正确值。
    anim.fillMode = kCAFillModeForwards;
    anim.removedOnCompletion = NO;
    [_progressLayer addAnimation:anim forKey:@"strokeEnd"];
    _progressLayer.strokeEnd = _progress;
}

#pragma mark - Setter

- (void)setProgressColor:(UIColor *)progressColor {
    _progressColor = progressColor;
    _progressLayer.strokeColor = progressColor.CGColor;
}

- (void)setTrackColor:(UIColor *)trackColor {
    _trackColor = trackColor;
    _trackLayer.strokeColor = trackColor.CGColor;
}

- (void)setLineWidth:(CGFloat)lineWidth {
    _lineWidth = lineWidth;
    _trackLayer.lineWidth = lineWidth;
    _progressLayer.lineWidth = lineWidth;
    [self setNeedsLayout];
}

@end
