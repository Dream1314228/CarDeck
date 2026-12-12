#import "UZCarBodyView.h"
#import "UZDesignTokens.h"

@implementation UZCarBodyView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.contentMode = UIViewContentModeRedraw;
        self.doors = @[@0, @0, @0, @0];
        self.windows = @[@0, @0, @0, @0];
        UIColor *bg = [UZColorToken fillMuted];
        self.backgroundColor = UIColor.clearColor;
        (void)bg;
    }
    return self;
}

- (void)setDoors:(NSArray<NSNumber *> *)doors { _doors = [doors copy]; [self setNeedsDisplay]; }
- (void)setWindows:(NSArray<NSNumber *> *)windows { _windows = [windows copy]; [self setNeedsDisplay]; }
- (void)setTrunkOpen:(BOOL)v { _trunkOpen = v; [self setNeedsDisplay]; }
- (void)setHoodOpen:(BOOL)v { _hoodOpen = v; [self setNeedsDisplay]; }
- (void)setSunroofOpen:(BOOL)v { _sunroofOpen = v; [self setNeedsDisplay]; }
- (void)setLocked:(BOOL)v { _locked = v; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    CGFloat W = CGRectGetWidth(rect), H = CGRectGetHeight(rect);
    CGFloat carW = MIN(W * 0.46, 150);
    CGFloat carH = MIN(H - 12, 250);
    CGFloat x = (W - carW) / 2, y = (H - carH) / 2;
    CGFloat r = carW * 0.30;

    // 1) 车身
    UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(x, y, carW, carH)
                                                   cornerRadius:r];
    body.lineWidth = 1.5;
    [[UZColorToken separator] setStroke];
    [[UZColorToken surface] setFill];
    [body fill];
    [body stroke];

    // 2) 前后挡风（梯形）
    CGFloat wsH = carH * 0.17, wsInset = carW * 0.13;
    UIBezierPath *front = [UIBezierPath bezierPath];
    [front moveToPoint:CGPointMake(x + wsInset, y + r * 0.45)];
    [front addLineToPoint:CGPointMake(x + carW - wsInset, y + r * 0.45)];
    [front addLineToPoint:CGPointMake(x + carW - wsInset * 0.55, y + wsH + r * 0.45)];
    [front addLineToPoint:CGPointMake(x + wsInset * 0.55, y + wsH + r * 0.45)];
    [front closePath];
    [[UZColorToken fillMuted] setFill];
    [front fill];
    [front applyTransform:CGAffineTransformTranslate(CGAffineTransformMakeScale(1, -1), 0, -(2 * y + carH))];
    [front fill];
    [front applyTransform:CGAffineTransformTranslate(CGAffineTransformMakeScale(1, -1), 0, -(2 * y + carH))];

    // 3) 四门 + 四窗：车身左右各两段
    CGFloat dw = carW * 0.045;                 // 门线厚度
    CGFloat segH = carH * 0.24;
    CGFloat topDoorY = y + carH * 0.26;
    CGFloat botDoorY = y + carH * 0.52;
    BOOL (^open)(NSInteger) = ^BOOL(NSInteger i) {
        return i < (NSInteger)self.doors.count && [self.doors[i] boolValue];
    };
    CGFloat (^winOpen)(NSInteger) = ^CGFloat(NSInteger i) {
        return i < (NSInteger)self.windows.count ? MIN(1.0, MAX(0.0, [self.windows[i] doubleValue])) : 0;
    };

    for (NSInteger i = 0; i < 4; i++) {
        BOOL left = (i % 2 == 0);
        CGFloat yy = (i < 2) ? topDoorY : botDoorY;
        CGFloat lineX = left ? x + 1 : x + carW - 1 - dw;
        BOOL isOpen = open(i);

        // 门：关=分隔线；开=朝车内让开的琥珀短棒
        CGRect doorRect = CGRectMake(lineX, yy, dw, segH);
        UIBezierPath *door = [UIBezierPath bezierPathWithRoundedRect:doorRect cornerRadius:dw / 2];
        if (isOpen) {
            [[UZColorToken warn] setFill];
            [door fill];
        } else {
            [[UZColorToken separator] setFill];
            [door fill];
        }

        // 窗：门内侧的蓝色条，长度随开度
        CGFloat wInset = carW * 0.05;
        CGFloat winH = segH * 0.72;
        CGFloat openW = wInset + winOpen(i) * carW * 0.10;
        CGRect winRect = CGRectMake(left ? x + wInset : x + carW - wInset - openW,
                                    yy + (segH - winH) / 2, openW, winH);
        UIBezierPath *win = [UIBezierPath bezierPathWithRoundedRect:winRect cornerRadius:3];
        [[[UZColorToken accentViolet] colorWithAlphaComponent:0.18 + 0.55 * winOpen(i)] setFill];
        [win fill];
    }

    // 4) 天窗
    CGFloat srW = carW * 0.52, srH = carH * 0.16;
    CGRect sr = CGRectMake(x + (carW - srW) / 2, y + carH * 0.36, srW, srH);
    UIBezierPath *sroof = [UIBezierPath bezierPathWithRoundedRect:sr cornerRadius:4];
    [sroof setLineWidth:1.2];
    [(self.sunroofOpen ? [UZColorToken warn] : [UZColorToken textTertiary]) setStroke];
    [(self.sunroofOpen
        ? [[UZColorToken warn] colorWithAlphaComponent:0.16]
        : [UZColorToken fillMuted]) setFill];
    [sroof fill];
    [sroof stroke];

    // 5) 前盖 / 后备厢：车头车尾的横条
    CGFloat capW = carW * 0.56, capH = 5;
    CGRect hood = CGRectMake(x + (carW - capW) / 2, y + 5, capW, capH);
    CGRect trunk = CGRectMake(x + (carW - capW) / 2, y + carH - 5 - capH, capW, capH);
    for (NSValue *v in @[[NSValue valueWithCGRect:hood], [NSValue valueWithCGRect:trunk]]) {
        CGRect rr = v.CGRectValue;
        BOOL isHood = (rr.origin.y < y + carH / 2);
        BOOL isOpen = isHood ? self.hoodOpen : self.trunkOpen;
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:rr cornerRadius:capH / 2];
        [(isOpen ? [UZColorToken warn] : [UZColorToken separator]) setFill];
        [p fill];
    }

    // 6) 车顶中央：锁状态小圆点 + 文本
    NSDictionary *attrs = @{NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightMedium],
                            NSForegroundColorAttributeName: [UZColorToken textSecondary]};
    NSString *lockText = self.locked ? @"已锁车" : @"未锁车";
    CGSize ts = [lockText sizeWithAttributes:attrs];
    CGPoint tp = CGPointMake(x + (carW - ts.width) / 2, y + carH * 0.58);
    [lockText drawAtPoint:tp withAttributes:attrs];
    CGFloat dotR = 3;
    UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:
        CGRectMake(tp.x + ts.width / 2 - dotR, tp.y + ts.height + 4, dotR * 2, dotR * 2)];
    [(self.locked ? [UZColorToken ok] : [UZColorToken warn]) setFill];
    [dot fill];
}

@end
