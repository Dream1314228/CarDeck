//
//  UZVoltageChartView.m
//

#import "UZVoltageChartView.h"
#import "UZDesignTokens.h"

@implementation UZVoltageChartConfig
- (instancetype)init {
    self = [super init];
    if (self) {
        _voltages = @[];
        _outlierIndex = 0;
        _yMin = 3.075;
        _yMax = 3.225;
    }
    return self;
}
@end

@interface UZVoltageChartView ()
@property (nonatomic, strong) UZVoltageChartConfig *config;
@end

@implementation UZVoltageChartView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        // 透明背景 + opaque=NO，使卡片背景透出，避免Quartz绘制区域被裁剪成黑块。
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.contentMode = UIViewContentModeRedraw; // bounds 变化时重绘
        _config = [UZVoltageChartConfig new];
    }
    return self;
}

- (void)configure:(UZVoltageChartConfig *)config {
    self.config = config;
    // setNeedsDisplay 标记图层为「需重绘」，系统在下一次绘制周期统一调用 drawRect:，
    // 切勿直接调用 drawRect:（由系统负责创建图形上下文）。
    [self setNeedsDisplay];
}

#pragma mark - Core Graphics 绘制

- (void)drawRect:(CGRect)rect {
    [super drawRect:rect];

    NSArray<NSNumber *> *values = self.config.voltages;
    if (values.count < 2) return;

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    const CGFloat padL = 8, padR = 8, padT = 14, padB = 20;
    CGFloat W = CGRectGetWidth(rect), H = CGRectGetHeight(rect);
    CGFloat plotW = W - padL - padR;
    CGFloat plotH = H - padT - padB;
    double yMin = self.config.yMin, yMax = self.config.yMax;

    // 坐标映射：数据值 → 视图坐标。Y 轴翻转（Core Graphics 原点在左下，UIKit 在左上）。
    CGFloat (^mapX)(NSInteger) = ^CGFloat(NSInteger i) {
        return padL + (CGFloat)i / (CGFloat)(values.count - 1) * plotW;
    };
    CGFloat (^mapY)(double) = ^CGFloat(double v) {
        double clamped = MIN(MAX(v, yMin), yMax);
        return padT + (CGFloat)((yMax - clamped) / (yMax - yMin)) * plotH;
    };

    // 1) 水平网格虚线（3.08 / 3.14 / 3.20 V）
    CGContextSetLineDash(ctx, 0, (CGFloat[]){3, 4}, 2);
    CGContextSetStrokeColorWithColor(ctx, [UZColorToken separator].CGColor);
    CGContextSetLineWidth(ctx, 1.0);
    for (double gv = 3.08; gv <= 3.201; gv += 0.06) {
        CGFloat y = mapY(gv);
        CGContextMoveToPoint(ctx, padL, y);
        CGContextAddLineToPoint(ctx, W - padR, y);
    }
    CGContextStrokePath(ctx);
    CGContextSetLineDash(ctx, 0, NULL, 0); // 恢复实线，避免影响后续折线

    // 2) 面积渐变填充：CGGradientCreateWithColors + 垂直方向渐变
    CGMutablePathRef area = CGPathCreateMutable();
    CGPathMoveToPoint(area, NULL, mapX(0), mapY(values[0].doubleValue));
    for (NSInteger i = 1; i < (NSInteger)values.count; i++) {
        CGPathAddLineToPoint(area, NULL, mapX(i), mapY(values[i].doubleValue));
    }
    CGPathAddLineToPoint(area, NULL, mapX(values.count - 1), H - padB);
    CGPathAddLineToPoint(area, NULL, mapX(0), H - padB);
    CGPathCloseSubpath(area);

    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, area);
    CGContextClip(ctx); // 裁剪到面积区域，下面的渐变仅在该区域内绘制
    CGFloat locs[] = {0.0, 1.0};
    CGFloat comps[] = {
        0.18, 0.49, 0.36, 0.24,   // 顶部：品牌绿 alpha 0.24
        0.18, 0.49, 0.36, 0.01    // 底部：近透明
    };
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef grad = CGGradientCreateWithColorComponents(space, comps, locs, 2);
    CGContextDrawLinearGradient(ctx, grad,
                                CGPointMake(0, padT), CGPointMake(0, H - padB),
                                kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(grad);
    CGColorSpaceRelease(space);
    CGContextRestoreGState(ctx);
    CGPathRelease(area);

    // 3) 折线主序列：贝塞尔路径逐点连线（线段足够密时用 polyline 即可）
    UIBezierPath *line = [UIBezierPath bezierPath];
    [line moveToPoint:CGPointMake(mapX(0), mapY(values[0].doubleValue))];
    for (NSInteger i = 1; i < (NSInteger)values.count; i++) {
        [line addLineToPoint:CGPointMake(mapX(i), mapY(values[i].doubleValue))];
    }
    [line setLineWidth:1.8];
    [line setLineJoinStyle:kCGLineJoinRound];
    [[UZColorToken brand] setStroke];
    [line stroke];

    // 4) 离群节标注：实心圆点 + 数值文本
    NSInteger oi = self.config.outlierIndex;
    if (oi > 0 && oi <= (NSInteger)values.count) {
        NSInteger idx = oi - 1; // 转 0-based
        CGPoint p = CGPointMake(mapX(idx), mapY(values[idx].doubleValue));
        [[UZColorToken warn] setFill];
        CGContextFillEllipseInRect(ctx, CGRectMake(p.x - 4, p.y - 4, 8, 8));

        NSString *label = [NSString stringWithFormat:@"#%ld · %.3f", (long)oi, values[idx].doubleValue];
        NSDictionary *attrs = @{NSFontAttributeName: [UZFontToken metricNumber:10 weight:UIFontWeightMedium],
                                NSForegroundColorAttributeName: [UZColorToken warn]};
        [label drawAtPoint:CGPointMake(p.x - 54, p.y + 12) withAttributes:attrs];
    }

    // 5) 两端 X 轴说明
    NSDictionary *axisAttrs = @{NSFontAttributeName: [UZFontToken caption:9.5],
                                NSForegroundColorAttributeName: [UZColorToken textTertiary]};
    [@"第1节" drawAtPoint:CGPointMake(padL, H - 12) withAttributes:axisAttrs];
    NSString *last = [NSString stringWithFormat:@"第%ld节", (long)values.count];
    CGSize lastSize = [last sizeWithAttributes:axisAttrs];
    [last drawAtPoint:CGPointMake(W - padR - lastSize.width, H - 12) withAttributes:axisAttrs];
}

@end
