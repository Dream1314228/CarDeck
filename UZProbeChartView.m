#import "UZProbeChartView.h"
#import "UZDesignTokens.h"

@implementation UZProbeChartView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.contentMode = UIViewContentModeRedraw;
        _probes = @[];
        _minTemp = 0;
        _maxTemp = 0;
    }
    return self;
}

+ (BOOL)valid:(double)v {
    // 车机未接的探针上报 215；再排除明显越界的值
    return v > -40 && v < 90;
}

- (void)configureWithProbes:(NSArray<NSNumber *> *)probes declared:(NSInteger)declared {
    _probes = [probes copy] ?: @[];
    _declaredCount = declared > 0 ? declared : (NSInteger)_probes.count;

    double mn = 1000, mx = -1000;
    NSInteger n = 0;
    for (NSNumber *x in _probes) {
        double v = x.doubleValue;
        if (![UZProbeChartView valid:v]) continue;
        mn = MIN(mn, v); mx = MAX(mx, v); n++;
    }
    _validCount = n;
    _minTemp = n ? mn : 0;
    _maxTemp = n ? mx : 0;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat W = CGRectGetWidth(rect), H = CGRectGetHeight(rect);
    const CGFloat padT = 18, padB = 18, padL = 4, padR = 4;
    CGFloat plotH = H - padT - padB;
    NSInteger total = MAX(self.declaredCount, (NSInteger)self.probes.count);
    if (total <= 0) return;

    double lo = self.minTemp, hi = self.maxTemp;
    if (self.validCount == 0) { lo = 0; hi = 1; }
    if (hi - lo < 4) { lo -= 2; hi += 2; }            // 温差小时放大，避免柱子一样高
    if (hi <= lo) hi = lo + 1;

    CGFloat slot = (W - padL - padR) / total;
    CGFloat barW = MAX(3.0, slot * 0.52);

    NSDictionary *topAttrs = @{NSFontAttributeName: [UZFontToken metricNumber:9.5 weight:UIFontWeightRegular],
                               NSForegroundColorAttributeName: [UZColorToken textTertiary]};

    for (NSInteger i = 0; i < total; i++) {
        CGFloat cx = padL + slot * (i + 0.5);
        CGRect slotRect = CGRectMake(cx - barW / 2, padT, barW, plotH);

        if (i >= (NSInteger)self.probes.count) continue;
        double v = self.probes[i].doubleValue;
        BOOL ok = [UZProbeChartView valid:v];

        // 底槽
        UIBezierPath *track = [UIBezierPath bezierPathWithRoundedRect:slotRect cornerRadius:barW / 2];
        [[UZColorToken fillMuted] setFill];
        [track fill];
        if (!ok) continue;

        CGFloat ratio = (CGFloat)((v - lo) / (hi - lo));
        ratio = MAX(0.04, MIN(1.0, ratio));
        CGFloat h = plotH * ratio;
        CGRect bar = CGRectMake(cx - barW / 2, padT + plotH - h, barW, h);

        UIColor *color = v >= 40 ? [UZColorToken warn] : (v <= 0 ? [UZColorToken accentViolet] : [UZColorToken ok]);
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:bar cornerRadius:barW / 2];
        [color setFill];
        [p fill];
    }

    // 顶部极值
    if (self.validCount) {
        NSString *hiText = [NSString stringWithFormat:@"最高 %.0f°", self.maxTemp];
        [hiText drawAtPoint:CGPointMake(padL, 0) withAttributes:topAttrs];
        NSString *loText = [NSString stringWithFormat:@"最低 %.0f°", self.minTemp];
        CGSize s = [loText sizeWithAttributes:topAttrs];
        [loText drawAtPoint:CGPointMake(W - padR - s.width, 0) withAttributes:topAttrs];
    }

    NSDictionary *axisAttrs = @{NSFontAttributeName: [UZFontToken caption:9.5],
                                NSForegroundColorAttributeName: [UZColorToken textTertiary]};
    [@"#1" drawAtPoint:CGPointMake(padL, H - 13) withAttributes:axisAttrs];
    NSString *last = [NSString stringWithFormat:@"#%ld", (long)total];
    CGSize ls = [last sizeWithAttributes:axisAttrs];
    [last drawAtPoint:CGPointMake(W - padR - ls.width, H - 13) withAttributes:axisAttrs];
}

@end
