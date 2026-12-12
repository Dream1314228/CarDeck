#import "UZBlocks.h"
#import "UZTheme.h"
#import "UZStore.h"

#pragma mark - 基础件

UIView *UZPanel(void) {
    UIView *v = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    v.backgroundColor = [UZColorToken surface];
    v.layer.cornerRadius = 16;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.layer.borderWidth = 1.0 / [UIScreen mainScreen].scale;
    v.layer.borderColor = [UZColorToken separator].CGColor;
    v.clipsToBounds = YES;
    return v;
}

UIView *UZHairline(void) {
    UIView *v = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    v.backgroundColor = [UZColorToken separator];
    return v;
}

UIView *UZHairlineV(void) {
    UIView *v = UZHairline();
    return v;
}

UILabel *UZMicro(NSString *text) {
    UILabel *l = [UILabel new];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    l.attributedText = [[NSAttributedString alloc] initWithString:(text ?: @"")
        attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:10.5 weight:UIFontWeightSemibold],
                     NSForegroundColorAttributeName: [UZColorToken textTertiary],
                     NSKernAttributeName: @0.4}];
    l.numberOfLines = 1;
    return l;
}

UILabel *UZTxt(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *l = [UILabel new];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    l.text = text;
    l.font = [UIFont systemFontOfSize:size weight:weight];
    l.textColor = color;
    l.numberOfLines = 1;
    return l;
}

UILabel *UZNum(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *l = UZTxt(text, size, weight, color);
    l.font = [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.7;
    return l;
}

UIImageView *UZSymbol(NSString *symbol, UIColor *tint, CGFloat size) {
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    iv.tintColor = tint;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    [iv.widthAnchor constraintEqualToConstant:size].active = YES;
    [iv.heightAnchor constraintEqualToConstant:size].active = YES;
    return iv;
}

UIView *UZIconWell(NSString *symbol, UIColor *tint, CGFloat size) {
    UIView *well = [UIView new];
    well.translatesAutoresizingMaskIntoConstraints = NO;
    well.backgroundColor = [tint colorWithAlphaComponent:0.12];
    well.layer.cornerRadius = size * 0.30;
    UIImageView *iv = UZSymbol(symbol, tint, size * 0.52);
    [well addSubview:iv];
    [well.widthAnchor constraintEqualToConstant:size].active = YES;
    [well.heightAnchor constraintEqualToConstant:size].active = YES;
    [NSLayoutConstraint activateConstraints:@[
        [iv.centerXAnchor constraintEqualToAnchor:well.centerXAnchor],
        [iv.centerYAnchor constraintEqualToAnchor:well.centerYAnchor]]];
    return well;
}

UIView *UZDot(UIColor *color, CGFloat d) {
    UIView *v = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    v.backgroundColor = color;
    v.layer.cornerRadius = d / 2.0;
    [v.widthAnchor constraintEqualToConstant:d].active = YES;
    [v.heightAnchor constraintEqualToConstant:d].active = YES;
    return v;
}

UIView *UZChip(NSString *text, BOOL on, UIColor *tint) {
    UIColor *c = tint ?: [UZTheme brand];
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = on ? [c colorWithAlphaComponent:0.10] : [UZColorToken fillMuted];
    box.layer.cornerRadius = 7;
    UILabel *l = UZTxt(text, 11, UIFontWeightMedium, on ? c : [UZColorToken textTertiary]);
    l.numberOfLines = 1;
    [box addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:7],
        [l.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-7],
        [l.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
        [box.heightAnchor constraintEqualToConstant:21]]];
    return box;
}

#pragma mark - 指标格

@implementation UZStat
+ (instancetype)key:(NSString *)key value:(NSString *)value unit:(NSString *)unit
               foot:(NSString *)foot tint:(UIColor *)tint {
    UZStat *s = [UZStat new];
    s.key = key ?: @"";
    s.value = value ?: @"—";
    s.unit = unit;
    s.foot = foot;
    s.tint = tint;
    return s;
}
@end

static UIView *UZStatCell(UZStat *s) {
    UIView *cell = [UIView new];
    cell.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *key = UZMicro(s.key);
    UIStackView *val = [UIStackView new];
    val.axis = UILayoutConstraintAxisHorizontal;
    val.alignment = UIStackViewAlignmentLastBaseline;
    val.spacing = 2;
    val.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *num = UZNum(s.value, 19, UIFontWeightSemibold, s.tint ?: [UZColorToken textPrimary]);
    [val addArrangedSubview:num];
    if (s.unit.length) {
        UILabel *u = UZTxt(s.unit, 10, UIFontWeightMedium, [UZColorToken textTertiary]);
        [val addArrangedSubview:u];
    }

    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.alignment = UIStackViewAlignmentLeading;
    col.spacing = 3;
    col.translatesAutoresizingMaskIntoConstraints = NO;
    [col addArrangedSubview:key];
    [col addArrangedSubview:val];
    if (s.foot.length) {
        UILabel *f = UZTxt(s.foot, 10, UIFontWeightRegular, [UZColorToken textTertiary]);
        f.adjustsFontSizeToFitWidth = YES;
        f.minimumScaleFactor = 0.75;
        [col addArrangedSubview:f];
    }
    [cell addSubview:col];
    [NSLayoutConstraint activateConstraints:@[
        [col.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:12],
        [col.trailingAnchor constraintLessThanOrEqualToAnchor:cell.trailingAnchor constant:-8],
        [col.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor]]];
    return cell;
}

/// 一行：等宽单元格 + 固定宽细分隔线
static UIView *UZChainRow(NSArray<UIView *> *cells) {
    UIView *row = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *firstCell = nil;
    UIView *prev = nil;
    for (NSUInteger i = 0; i < cells.count; i++) {
        UIView *v = cells[i];
        BOOL isHair = [v.accessibilityIdentifier isEqualToString:@"hair"];
        [row addSubview:v];
        if (!prev) {
            [v.leadingAnchor constraintEqualToAnchor:row.leadingAnchor].active = YES;
        } else {
            [v.leadingAnchor constraintEqualToAnchor:prev.trailingAnchor].active = YES;
        }
        [v.topAnchor constraintEqualToAnchor:row.topAnchor].active = YES;
        [v.bottomAnchor constraintEqualToAnchor:row.bottomAnchor].active = YES;
        if (isHair) {
            [v.widthAnchor constraintEqualToConstant:0.5].active = YES;
        } else if (!firstCell) {
            firstCell = v;
        } else {
            [v.widthAnchor constraintEqualToAnchor:firstCell.widthAnchor].active = YES;
        }
        prev = v;
    }
    if (prev) [prev.trailingAnchor constraintEqualToAnchor:row.trailingAnchor].active = YES;
    return row;
}

UIView *UZStatGrid(NSArray<UZStat *> *items, NSInteger cols, CGFloat cellH) {
    UIView *panel = UZPanel();
    UIStackView *rows = [UIStackView new];
    rows.axis = UILayoutConstraintAxisVertical;
    rows.spacing = 0;
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    [panel addSubview:rows];

    NSInteger n = (NSInteger)items.count;
    NSInteger lineCount = (n + cols - 1) / cols;
    for (NSInteger r = 0; r < lineCount; r++) {
        if (r > 0) {
            UIView *h = UZHairline();
            [h.heightAnchor constraintEqualToConstant:0.5].active = YES;
            [rows addArrangedSubview:h];
        }
        NSMutableArray *cells = [NSMutableArray array];
        for (NSInteger c = 0; c < cols; c++) {
            NSInteger idx = r * cols + c;
            if (idx >= n) break;
            if (c > 0) {
                UIView *hv = UZHairlineV();
                hv.accessibilityIdentifier = @"hair";
                [cells addObject:hv];
            }
            [cells addObject:UZStatCell(items[idx])];
        }
        UIView *row = UZChainRow(cells);
        [row.heightAnchor constraintEqualToConstant:cellH].active = YES;
        [rows addArrangedSubview:row];
    }

    [NSLayoutConstraint activateConstraints:@[
        [rows.topAnchor constraintEqualToAnchor:panel.topAnchor],
        [rows.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor],
        [rows.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor]]];
    return panel;
}

#pragma mark - 行表

UIView *UZRowTable(NSArray<NSArray *> *rows, CGFloat rowH) {
    UIView *panel = UZPanel();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 0;
    col.translatesAutoresizingMaskIntoConstraints = NO;

    for (NSUInteger i = 0; i < rows.count; i++) {
        NSArray *r = rows[i];
        NSString *k = r.count > 0 ? [r[0] description] : @"";
        NSString *v = r.count > 1 ? [r[1] description] : @"";
        UIColor *tint = (r.count > 2 && [r[2] isKindOfClass:UIColor.class]) ? r[2] : [UZColorToken textPrimary];

        UIView *row = [UIView new];
        row.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *kl = UZTxt(k, 13, UIFontWeightRegular, [UZColorToken textSecondary]);
        UILabel *vl = UZNum(v, 13, UIFontWeightSemibold, tint);
        vl.textAlignment = NSTextAlignmentRight;
        vl.numberOfLines = 1;
        [vl setContentCompressionResistancePriority:751 forAxis:UILayoutConstraintAxisHorizontal];
        [row addSubview:kl];
        [row addSubview:vl];
        [NSLayoutConstraint activateConstraints:@[
            [kl.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:14],
            [kl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [vl.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-14],
            [vl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [vl.leadingAnchor constraintGreaterThanOrEqualToAnchor:kl.trailingAnchor constant:10],
            [row.heightAnchor constraintEqualToConstant:rowH]]];
        [col addArrangedSubview:row];

        if (i + 1 < rows.count) {
            UIView *wrap = [UIView new];
            wrap.translatesAutoresizingMaskIntoConstraints = NO;
            UIView *h = UZHairline();
            [wrap addSubview:h];
            [NSLayoutConstraint activateConstraints:@[
                [h.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:14],
                [h.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
                [h.topAnchor constraintEqualToAnchor:wrap.topAnchor],
                [h.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
                [wrap.heightAnchor constraintEqualToConstant:0.5]]];
            [col addArrangedSubview:wrap];
        }
    }

    [panel addSubview:col];
    [NSLayoutConstraint activateConstraints:@[
        [col.topAnchor constraintEqualToAnchor:panel.topAnchor],
        [col.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor],
        [col.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor],
        [col.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor]]];
    return panel;
}

UIView *UZSectionHead(NSString *title, NSString *right) {
    UIView *row = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *l = UZMicro(title);
    [row addSubview:l];
    NSMutableArray *cons = [NSMutableArray arrayWithArray:@[
        [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2],
        [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [row.heightAnchor constraintEqualToConstant:22]]];
    if (right.length) {
        UILabel *r = UZTxt(right, 11, UIFontWeightMedium, [UZColorToken textTertiary]);
        r.textAlignment = NSTextAlignmentRight;
        [row addSubview:r];
        [cons addObjectsFromArray:@[
            [r.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-2],
            [r.centerYAnchor constraintEqualToAnchor:row.centerYAnchor]]];
    }
    [NSLayoutConstraint activateConstraints:cons];
    return row;
}

UIView *UZSplitBar(NSArray<NSNumber *> *values, NSArray<UIColor *> *colors, CGFloat height) {
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = [UZColorToken fillMuted];
    box.layer.cornerRadius = height / 2;
    box.clipsToBounds = YES;

    double total = 0;
    for (NSNumber *n in values) total += MAX(0, n.doubleValue);
    if (total <= 0) total = 1;

    UIView *prev = nil;
    for (NSUInteger i = 0; i < values.count; i++) {
        UIView *seg = [UIView new];
        seg.translatesAutoresizingMaskIntoConstraints = NO;
        seg.backgroundColor = i < colors.count ? colors[i] : [UZTheme brand];
        [box addSubview:seg];
        [seg.topAnchor constraintEqualToAnchor:box.topAnchor].active = YES;
        [seg.bottomAnchor constraintEqualToAnchor:box.bottomAnchor].active = YES;
        [seg.leadingAnchor constraintEqualToAnchor:(prev ? prev.trailingAnchor : box.leadingAnchor)].active = YES;
        double frac = MAX(0, values[i].doubleValue) / total;
        [seg.widthAnchor constraintEqualToAnchor:box.widthAnchor multiplier:MAX(0.001, frac)].active = YES;
        prev = seg;
    }
    [box.heightAnchor constraintEqualToConstant:height].active = YES;
    return box;
}

#pragma mark - 页骨架

@interface UZGradientBacking : UIView
@end
@implementation UZGradientBacking
+ (Class)layerClass { return CAGradientLayer.class; }
@end

@implementation UZBoard {
    BOOL _needsRebuild;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UZColorToken background];
    [self buildWash];

    _scroll = [UIScrollView new];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.alwaysBounceVertical = YES;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _scroll.contentInset = UIEdgeInsetsMake(0, 0, 96, 0);
    [self.view addSubview:_scroll];

    _stack = [UIStackView new];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 10;
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_stack];

    [NSLayoutConstraint activateConstraints:@[
        [_scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [_stack.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor constant:4],
        [_stack.leadingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.leadingAnchor constant:20],
        [_stack.trailingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.trailingAnchor constant:-20],
        [_stack.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor constant:-28],
        [_stack.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor constant:-40]]];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleTheme)
                                                 name:UZThemeDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleData)
                                                 name:UZStoreDidUpdateNotification object:nil];

    [self rebuild];
}

- (void)buildWash {
    for (UIView *v in self.view.subviews) if ([v isKindOfClass:UZGradientBacking.class]) [v removeFromSuperview];
    UZGradientBacking *bg = [UZGradientBacking new];
    bg.translatesAutoresizingMaskIntoConstraints = NO;
    bg.userInteractionEnabled = NO;
    CAGradientLayer *g = (CAGradientLayer *)bg.layer;
    g.colors = @[(__bridge id)[UZTheme brandSoft].CGColor,
                 (__bridge id)[UZColorToken background].CGColor];
    g.startPoint = CGPointMake(0.0, 0.0);
    g.endPoint = CGPointMake(0.0, 0.34);
    [self.view insertSubview:bg atIndex:0];
    [NSLayoutConstraint activateConstraints:@[
        [bg.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [bg.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bg.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bg.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    BOOL isRoot = self.navigationController.viewControllers.firstObject == self;
    [self.navigationController setNavigationBarHidden:isRoot animated:NO];
    if (_needsRebuild) { _needsRebuild = NO; [self rebuild]; }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    BOOL isRoot = self.navigationController.viewControllers.firstObject == self;
    if (isRoot) [self.navigationController setNavigationBarHidden:NO animated:NO];
}

- (void)handleTheme {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self buildWash];
        if (self.view.window) [self rebuildKeepingOffset]; else self->_needsRebuild = YES;
    });
}

- (void)handleData {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.view.window) [self rebuildKeepingOffset]; else self->_needsRebuild = YES;
    });
}

/// 重绘后回到原来的阅读位置，避免 60 秒刷新把页面弹回顶部
- (void)rebuildKeepingOffset {
    CGFloat y = self.scroll.contentOffset.y;
    [self rebuild];
    [self.view layoutIfNeeded];
    CGFloat maxY = MAX(0, self.scroll.contentSize.height - self.scroll.bounds.size.height
                          + self.scroll.contentInset.bottom);
    self.scroll.contentOffset = CGPointMake(0, MIN(y, maxY));
}

- (void)onExternalChange { [self rebuild]; }

- (void)rebuild {}

- (void)reset {
    for (UIView *v in self.stack.arrangedSubviews) {
        [v removeFromSuperview];
    }
}

- (void)headerTitle:(NSString *)title meta:(NSString *)meta {
    UIView *row = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *t = UZTxt(title, 26, UIFontWeightBold, [UZColorToken textPrimary]);
    t.adjustsFontSizeToFitWidth = YES;
    t.minimumScaleFactor = 0.8;
    [row addSubview:t];
    NSMutableArray *cons = [NSMutableArray arrayWithArray:@[
        [t.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2],
        [t.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-2],
        [t.topAnchor constraintEqualToAnchor:row.topAnchor constant:4],
        [row.heightAnchor constraintEqualToConstant:38]]];
    if (meta.length) {
        UILabel *m = UZTxt(meta, 11, UIFontWeightMedium, [UZColorToken textTertiary]);
        m.textAlignment = NSTextAlignmentRight;
        m.numberOfLines = 1;
        [row addSubview:m];
        [cons addObjectsFromArray:@[
            [m.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-2],
            [m.centerYAnchor constraintEqualToAnchor:t.centerYAnchor],
            [m.leadingAnchor constraintGreaterThanOrEqualToAnchor:t.trailingAnchor constant:8]]];
    }
    [NSLayoutConstraint activateConstraints:cons];
    [self.stack addArrangedSubview:row];
    [self.stack setCustomSpacing:2 afterView:row];
}

- (UIStackView *)rowOf:(NSArray<UIView *> *)views spacing:(CGFloat)spacing {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = spacing;
    row.alignment = UIStackViewAlignmentFill;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *v in views) [row addArrangedSubview:v];
    for (NSUInteger i = 1; i < views.count; i++) {
        [views[i].widthAnchor constraintEqualToAnchor:views[0].widthAnchor].active = YES;
    }
    return row;
}

- (void)addPanel:(UIView *)panel height:(CGFloat)height {
    NSLayoutConstraint *h = [panel.heightAnchor constraintEqualToConstant:height];
    h.priority = 999;
    h.active = YES;
    [self.stack addArrangedSubview:panel];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
