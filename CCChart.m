#import "CCChart.h"
#import "UZTheme.h"
#import "CCAnim.h"

static UIColor *Purple(void)  { return [UZTheme brand]; }
static UIColor *PurpleLt(void){ return [UZTheme mix:[UZTheme brand] white:0.32]; }
static UIColor *Orange(void)  { return [UIColor colorWithRed:0.984 green:0.573 blue:0.235 alpha:1]; }
static UIColor *Green(void)   { return [UIColor colorWithRed:0.204 green:0.827 blue:0.600 alpha:1]; }
static UIColor *TxtDim(void)  { return [UIColor colorWithWhite:0.62 alpha:1]; }
static UIColor *Txt(void)     { return [UIColor colorWithWhite:0.96 alpha:1]; }

static UIFont *NumFont(CGFloat size, UIFontWeight w) {
    return [UIFont monospacedDigitSystemFontOfSize:size weight:w];
}

static UIColor *Tone(NSInteger i) {
    switch (i) { case 1: return PurpleLt(); case 2: return Orange(); case 3: return Green(); default: return Purple(); }
}

@implementation CCRing {
    double _t;
    BOOL _played;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !_played && _progress > 0) {
        _played = YES;
        [self play];
    }
}

- (void)play {
    _t = 0;
    __weak typeof(self) w = self;
    [CCAnimator startWithDuration:0.7 onTick:^(double t) {
        CCRing *s = w; if (!s) return;
        s->_t = t;
        [s setNeedsDisplay];
    }];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.tint = Purple();
        self.opaque = NO;
    }
    return self;
}

- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 132); }

- (void)setProgress:(double)progress { _progress = MAX(0, MIN(1, progress)); [self setNeedsDisplay]; }
- (void)setValue:(NSString *)value { _value = [value copy]; [self setNeedsDisplay]; }
- (void)setCaption:(NSString *)caption { _caption = [caption copy]; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat side = MIN(rect.size.width, rect.size.height) - 16;
    CGRect box = CGRectMake((rect.size.width - side) / 2, (rect.size.height - side) / 2, side, side);
    CGFloat lw = 10;

    CGContextSetLineWidth(ctx, lw);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1 alpha:0.08].CGColor);
    CGContextStrokeEllipseInRect(ctx, CGRectInset(box, lw / 2, lw / 2));

    double p = self.progress * (_played ? _t : 1.0);
    if (p > 0.001) {
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineWidth(ctx, lw);
        CGContextSetStrokeColorWithColor(ctx, self.tint.CGColor);
        CGContextAddArc(ctx, CGRectGetMidX(box), CGRectGetMidY(box), side / 2 - lw / 2,
                        -M_PI_2, -M_PI_2 + 2 * M_PI * p, 0);
        CGContextStrokePath(ctx);
    }

    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.alignment = NSTextAlignmentCenter;
    NSString *v = self.value ?: @"";
    NSDictionary *va = @{NSFontAttributeName: NumFont(21, UIFontWeightSemibold),
                         NSForegroundColorAttributeName: Txt(), NSParagraphStyleAttributeName: ps};
    [v drawInRect:CGRectMake(box.origin.x, CGRectGetMidY(box) - 16, box.size.width, 26) withAttributes:va];

    NSDictionary *ca = @{NSFontAttributeName: [UIFont systemFontOfSize:11],
                         NSForegroundColorAttributeName: TxtDim(), NSParagraphStyleAttributeName: ps};
    [(self.caption ?: @"") drawInRect:CGRectMake(box.origin.x, CGRectGetMidY(box) + 10, box.size.width, 16)
                       withAttributes:ca];
}

@end

#pragma mark - 柱状图

@implementation CCBars {
    double _t;
    BOOL _played;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !_played) { _played = YES; [self play]; }
}

- (void)play {
    _t = 0;
    __weak typeof(self) w = self;
    [CCAnimator startWithDuration:0.7 onTick:^(double t) {
        CCBars *s = w; if (!s) return;
        s->_t = t;
        [s setNeedsDisplay];
    }];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
    }
    return self;
}

- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 150); }

- (void)setValues:(NSArray<NSNumber *> *)values { _values = [values copy]; [self setNeedsDisplay]; }
- (void)setLabels:(NSArray<NSString *> *)labels { _labels = [labels copy]; [self setNeedsDisplay]; }
- (void)setColors:(NSArray<NSNumber *> *)colors { _colors = [colors copy]; [self setNeedsDisplay]; }
- (void)setUnit:(NSString *)unit { _unit = [unit copy]; [self setNeedsDisplay]; }
- (void)setMaxValue:(double)maxValue { _maxValue = maxValue; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    NSArray *vals = self.values;
    if (!vals.count) return;
    CGFloat top = 22, bottom = 26, left = 4, right = 4;
    CGRect area = CGRectMake(left, top, rect.size.width - left - right, rect.size.height - top - bottom);

    double mx = self.maxValue;
    if (mx <= 0) { for (NSNumber *n in vals) mx = MAX(mx, n.doubleValue); }
    if (mx <= 0) mx = 1;

    NSUInteger n = vals.count;
    CGFloat slot = area.size.width / n;
    CGFloat bw = MIN(slot * 0.52, 34);

    NSDictionary *valAttr = @{NSFontAttributeName: NumFont(9.5, UIFontWeightMedium),
                              NSForegroundColorAttributeName: Txt()};
    NSDictionary *labAttr = @{NSFontAttributeName: NumFont(9.5, UIFontWeightRegular),
                              NSForegroundColorAttributeName: TxtDim()};

    // 基线
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1 alpha:0.08].CGColor);
    CGContextSetLineWidth(ctx, 1);
    CGContextMoveToPoint(ctx, area.origin.x, CGRectGetMaxY(area));
    CGContextAddLineToPoint(ctx, CGRectGetMaxX(area), CGRectGetMaxY(area));
    CGContextStrokePath(ctx);

    for (NSUInteger i = 0; i < n; i++) {
        double full = [vals[i] doubleValue];
        double v = full * (_played ? _t : 1.0);
        CGFloat h = (CGFloat)(v / mx) * area.size.height;
        if (h < 2) h = 2;
        CGFloat cx = area.origin.x + slot * (i + 0.5);
        CGRect bar = CGRectMake(cx - bw / 2, CGRectGetMaxY(area) - h, bw, h);

        NSInteger tone = self.colors.count > i ? [self.colors[i] integerValue] : 0;
        CGFloat alpha = (double)(full / mx);
        UIColor *c = Tone(tone);
        [c colorWithAlphaComponent:0.55 + 0.45 * alpha].setFill;
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:bar byRoundingCorners:UIRectCornerTopLeft | UIRectCornerTopRight
                                                     cornerRadii:CGSizeMake(4, 4)];
        [p fill];

        NSString *vs = [NSString stringWithFormat:@"%.0f", full * (_played ? _t : 1.0)];
        CGSize sz = [vs sizeWithAttributes:valAttr];
        [vs drawAtPoint:CGPointMake(cx - sz.width / 2, CGRectGetMinY(bar) - sz.height - 2) withAttributes:valAttr];

        if (i < self.labels.count) {
            NSString *ls = self.labels[i];
            CGSize lz = [ls sizeWithAttributes:labAttr];
            [ls drawAtPoint:CGPointMake(cx - lz.width / 2, CGRectGetMaxY(area) + 5) withAttributes:labAttr];
        }
    }
}

@end

#pragma mark - 折线图

@implementation CCLine {
    double _t;
    BOOL _played;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !_played) { _played = YES; [self play]; }
}

- (void)play {
    _t = 0;
    __weak typeof(self) w = self;
    [CCAnimator startWithDuration:0.8 onTick:^(double t) {
        CCLine *s = w; if (!s) return;
        s->_t = t;
        [s setNeedsDisplay];
    }];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.highlightIndex = -1;
    }
    return self;
}

- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 150); }

- (void)setValues:(NSArray<NSNumber *> *)values { _values = [values copy]; [self setNeedsDisplay]; }
- (void)setHighlightIndex:(NSInteger)i { _highlightIndex = i; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    NSArray *vals = self.values;
    if (vals.count < 2) return;
    CGFloat top = 20, bottom = 18, left = 4, right = 4;
    CGRect area = CGRectMake(left, top, rect.size.width - left - right, rect.size.height - top - bottom);

    double mn = 1e9, mx = -1e9;
    for (NSNumber *n in vals) { double v = n.doubleValue; if (v < mn) mn = v; if (v > mx) mx = v; }
    if (mx - mn < 1e-6) { mx += 0.01; mn -= 0.01; }
    double pad = (mx - mn) * 0.15;
    mn -= pad; mx += pad;

    NSUInteger n = vals.count;
    CGFloat stepX = area.size.width / (n - 1);
    UIBezierPath *line = [UIBezierPath bezierPath];
    for (NSUInteger i = 0; i < n; i++) {
        double v = [vals[i] doubleValue];
        CGFloat x = area.origin.x + stepX * i;
        CGFloat y = CGRectGetMaxY(area) - (v - mn) / (mx - mn) * area.size.height;
        if (i == 0) [line moveToPoint:CGPointMake(x, y)];
        else [line addLineToPoint:CGPointMake(x, y)];
    }

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (_played && _t < 1) {
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, CGRectMake(area.origin.x, 0, area.size.width * _t, rect.size.height));
    }

    UIBezierPath *fill = [line copy];
    [fill addLineToPoint:CGPointMake(CGRectGetMaxX(area), CGRectGetMaxY(area))];
    [fill addLineToPoint:CGPointMake(area.origin.x, CGRectGetMaxY(area))];
    [fill closePath];

    CGContextSaveGState(ctx);
    [fill addClip];
    CGFloat comps[8] = {0.545, 0.361, 0.965, 0.34, 0.545, 0.361, 0.965, 0.02};
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGGradientRef grad = CGGradientCreateWithColorComponents(sp, comps, NULL, 2);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, area.origin.y), CGPointMake(0, CGRectGetMaxY(area)), 0);
    CGGradientRelease(grad); CGColorSpaceRelease(sp);
    CGContextRestoreGState(ctx);

    [PurpleLt() setStroke];
    line.lineWidth = 1.6;
    [line stroke];

    if (_played && _t < 1) CGContextRestoreGState(ctx);

    // 高亮点
    if (self.highlightIndex >= 0 && (NSUInteger)self.highlightIndex < n) {
        NSUInteger i = self.highlightIndex;
        CGFloat x = area.origin.x + stepX * i;
        CGFloat y = CGRectGetMaxY(area) - ([vals[i] doubleValue] - mn) / (mx - mn) * area.size.height;
        UIBezierPath *dot = [UIBezierPath bezierPathWithArcCenter:CGPointMake(x, y) radius:4
                                                           startAngle:0 endAngle:2 * M_PI clockwise:YES];
        [Orange() setFill]; [dot fill];
        NSString *t = [NSString stringWithFormat:@"第 %lu 节", (unsigned long)(i + 1)];
        NSDictionary *a = @{NSFontAttributeName: NumFont(9.5, UIFontWeightMedium),
                            NSForegroundColorAttributeName: Orange()};
        CGSize sz = [t sizeWithAttributes:a];
        CGFloat tx = MIN(MAX(x - sz.width / 2, area.origin.x), CGRectGetMaxX(area) - sz.width);
        [t drawAtPoint:CGPointMake(tx, MAX(y - sz.height - 6, 0)) withAttributes:a];
    }

    NSDictionary *la = @{NSFontAttributeName: NumFont(9.5, UIFontWeightRegular),
                         NSForegroundColorAttributeName: TxtDim()};
    if (self.leftLabel.length) [self.leftLabel drawAtPoint:CGPointMake(area.origin.x, CGRectGetMaxY(area) + 2) withAttributes:la];
    if (self.rightLabel.length) {
        CGSize sz = [self.rightLabel sizeWithAttributes:la];
        [self.rightLabel drawAtPoint:CGPointMake(CGRectGetMaxX(area) - sz.width, CGRectGetMaxY(area) + 2) withAttributes:la];
    }
    if (self.unit.length) {
        NSString *u = [NSString stringWithFormat:@"%@  最高 %.3f  最低 %.3f", self.unit, mx - pad, mn + pad];
        NSDictionary *ua = @{NSFontAttributeName: NumFont(9.5, UIFontWeightRegular),
                             NSForegroundColorAttributeName: TxtDim()};
        [u drawAtPoint:CGPointMake(area.origin.x, 2) withAttributes:ua];
    }
}

@end
