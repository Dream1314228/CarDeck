#import "UZTrackView.h"
#import "UZDesignTokens.h"

@implementation UZTrackView

- (void)setPoints:(NSArray<NSDictionary *> *)points {
    _points = points;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    [[UIColor colorWithWhite:1 alpha:0.45] setFill];
    UIBezierPath *bg = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:18];
    [bg fill];

    NSArray *pts = self.points;
    if (pts.count < 2) {
        NSString *t = pts.count ? @"轨迹点不足（已记录 1 个）" : @"暂无轨迹，刷新车况后自动记录";
        NSDictionary *attr = @{NSFontAttributeName: [UIFont systemFontOfSize:12],
                               NSForegroundColorAttributeName: [UZColorToken textTertiary]};
        CGSize sz = [t sizeWithAttributes:attr];
        [t drawAtPoint:CGPointMake((rect.size.width - sz.width) / 2,
                                   (rect.size.height - sz.height) / 2) withAttributes:attr];
        return;
    }

    double minLat = 1e9, maxLat = -1e9, minLng = 1e9, maxLng = -1e9;
    for (NSDictionary *p in pts) {
        double la = [p[@"lat"] doubleValue], ln = [p[@"lng"] doubleValue];
        minLat = MIN(minLat, la); maxLat = MAX(maxLat, la);
        minLng = MIN(minLng, ln); maxLng = MAX(maxLng, ln);
    }
    double spanLat = MAX(maxLat - minLat, 1e-6), spanLng = MAX(maxLng - minLng, 1e-6);
    CGFloat pad = 18;
    CGFloat w = rect.size.width - pad * 2, h = rect.size.height - pad * 2;

    UIBezierPath *path = [UIBezierPath bezierPath];
    CGPoint first = CGPointZero, last = CGPointZero;
    for (NSUInteger i = 0; i < pts.count; i++) {
        double la = [pts[i][@"lat"] doubleValue], ln = [pts[i][@"lng"] doubleValue];
        CGFloat x = pad + (ln - minLng) / spanLng * w;
        CGFloat y = pad + (maxLat - la) / spanLat * h;
        if (i == 0) { first = CGPointMake(x, y); [path moveToPoint:first]; }
        else { [path addLineToPoint:CGPointMake(x, y)]; }
        last = CGPointMake(x, y);
    }
    [[UZColorToken brandDeep] setStroke];
    path.lineWidth = 2.5;
    path.lineJoinStyle = kCGLineJoinRound;
    [path stroke];

    [[UZColorToken ok] setFill];
    UIBezierPath *s = [UIBezierPath bezierPathWithArcCenter:first radius:4 startAngle:0 endAngle:M_PI * 2 clockwise:YES];
    [s fill];
    [[UZColorToken warn] setFill];
    UIBezierPath *e = [UIBezierPath bezierPathWithArcCenter:last radius:4.5 startAngle:0 endAngle:M_PI * 2 clockwise:YES];
    [e fill];
}

@end
