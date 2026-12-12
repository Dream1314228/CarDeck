#import "UZCellStripView.h"
#import "UZDesignTokens.h"

@interface UZCellStripView ()
@property (nonatomic, copy) NSArray<NSNumber *> *cells;
@end

@implementation UZCellStripView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)configureWithCells:(NSArray<NSNumber *> *)cells {
    self.cells = cells;
    [self setNeedsDisplay];
    _worstIndex = 0; _worstMv = 0;
    if (cells.count < 2) return;

    double sum = 0;
    for (NSNumber *n in cells) sum += n.doubleValue;
    double avg = sum / cells.count;
    double worst = 0;
    for (NSInteger i = 0; i < (NSInteger)cells.count; i++) {
        double dev = (cells[i].doubleValue - avg) * 1000.0;
        if (fabs(dev) > fabs(worst)) { worst = dev; _worstIndex = i + 1; }
    }
    _worstMv = worst;
}

- (void)drawRect:(CGRect)rect {
    NSArray<NSNumber *> *cells = self.cells;
    if (cells.count < 2) return;

    CGFloat W = CGRectGetWidth(rect), H = CGRectGetHeight(rect);
    const CGFloat padT = 10, padB = 4;
    CGFloat plotH = H - padT - padB;
    CGFloat midY = padT + plotH / 2;
    CGFloat slot = W / cells.count;
    CGFloat barW = MAX(1.2, slot * 0.72);

    double sum = 0;
    for (NSNumber *n in cells) sum += n.doubleValue;
    double avg = sum / cells.count;

    double maxDev = 1;
    for (NSNumber *n in cells) maxDev = MAX(maxDev, fabs((n.doubleValue - avg) * 1000.0));

    // 中线
    [[UZColorToken separator] setFill];
    UIRectFill(CGRectMake(0, midY - 0.5, W, 1));

    for (NSInteger i = 0; i < (NSInteger)cells.count; i++) {
        double mv = (cells[i].doubleValue - avg) * 1000.0;
        CGFloat h = MAX(1.0, (CGFloat)(fabs(mv) / maxDev) * (plotH / 2 - 1));
        CGRect bar = CGRectMake(slot * i + (slot - barW) / 2, mv >= 0 ? midY - h : midY, barW, h);
        UIColor *c = fabs(mv) < 5 ? [UZColorToken ok]
                    : (fabs(mv) < 15 ? [UZColorToken warn] : [UZColorToken danger]);
        [c setFill];
        UIRectFill(bar);
    }

    NSDictionary *attrs = @{NSFontAttributeName: [UZFontToken caption:9.5],
                            NSForegroundColorAttributeName: [UZColorToken textTertiary]};
    [@"均值" drawAtPoint:CGPointMake(0, midY + 2) withAttributes:attrs];
}

@end
