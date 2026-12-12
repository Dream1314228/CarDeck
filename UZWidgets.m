#import "UZWidgets.h"
#import "UZDesignTokens.h"
#import "UZTheme.h"

UIView *UZCard(void) {
    UIView *v = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    v.backgroundColor = [UZColorToken surface];
    v.layer.cornerRadius = 20;
    v.layer.borderWidth = 1.0 / [UIScreen mainScreen].scale;
    v.layer.borderColor = [UZColorToken separator].CGColor;
    v.layer.shadowColor = [UIColor colorWithWhite:0.2 alpha:0.05].CGColor;
    v.layer.shadowOffset = CGSizeMake(0, 5);
    v.layer.shadowRadius = 18;
    v.layer.shadowOpacity = 1.0;
    return v;
}

UILabel *UZLabel(id text, UIFont *font, UIColor *color) {
    UILabel *l = [UILabel new];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    // 接口字段常是 NSNumber，统一在入口转字符串（setText: 只收 NSString）。
    l.text = !text ? nil : ([text isKindOfClass:NSString.class] ? text : [text description]);
    l.font = font;
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}

UIStackView *UZVStack(CGFloat spacing) {
    UIStackView *s = [[UIStackView alloc] initWithFrame:CGRectZero];
    s.axis = UILayoutConstraintAxisVertical;
    s.spacing = spacing;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    return s;
}

UIStackView *UZHStack(CGFloat spacing) {
    UIStackView *s = [[UIStackView alloc] initWithFrame:CGRectZero];
    s.axis = UILayoutConstraintAxisHorizontal;
    s.spacing = spacing;
    s.alignment = UIStackViewAlignmentCenter;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    return s;
}

static NSString *UZText(id v) {
    if (!v || v == [NSNull null]) return @"—";
    if ([v isKindOfClass:NSString.class]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    if ([v isKindOfClass:NSArray.class]) return [(NSArray *)v componentsJoinedByString:@" / "];
    return [v description];
}

UIView *UZKeyValueRow(NSString *key, id value, UIColor *valueColor) {
    NSString *text = UZText(value);
    UIStackView *row = UZHStack(8);
    UILabel *k = UZLabel(UZText(key), [UZFontToken body:13 weight:UIFontWeightRegular], [UZColorToken textSecondary]);
    UILabel *v = UZLabel(text, [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium],
                         valueColor ?: [UZColorToken textPrimary]);
    v.textAlignment = NSTextAlignmentRight;
    v.numberOfLines = 0;
    [v setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh + 1
                                       forAxis:UILayoutConstraintAxisHorizontal];
    [row addArrangedSubview:k];
    [row addArrangedSubview:v];
    [k setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    return row;
}


UIView *UZMetricTile(NSString *title, NSString *value, NSString *unit, UIColor *accent) {
    UIStackView *v = UZVStack(2);
    UILabel *t = UZLabel(title, [UZFontToken caption:11], [UZColorToken textTertiary]);
    UIStackView *row = UZHStack(3);
    row.alignment = UIStackViewAlignmentLastBaseline;
    UILabel *val = UZLabel(value, [UZFontToken metricNumber:26 weight:UIFontWeightSemibold],
                           accent ?: [UZColorToken textPrimary]);
    val.adjustsFontSizeToFitWidth = YES;
    val.minimumScaleFactor = 0.6;
    [row addArrangedSubview:val];
    if (unit.length) {
        [row addArrangedSubview:UZLabel(unit, [UZFontToken caption:11], [UZColorToken textTertiary])];
    }
    [v addArrangedSubview:t];
    [v addArrangedSubview:row];
    return v;
}

UIView *UZStatusChip(NSString *title, BOOL on, UIColor *accent) {
    UIColor *c = accent ?: [UZColorToken brand];
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = on ? [c colorWithAlphaComponent:0.12] : [UZColorToken fillMuted];
    box.layer.cornerRadius = 11;
    UILabel *l = UZLabel(title, [UZFontToken caption:11],
                         on ? c : [UZColorToken textTertiary]);
    l.numberOfLines = 1;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.75;
    l.textAlignment = NSTextAlignmentCenter;
    [box addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.topAnchor constraintEqualToAnchor:box.topAnchor constant:6],
        [l.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-6],
        [l.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:9],
        [l.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-9]]];
    return box;
}

UIView *UZMicroRow(NSString *key, NSString *value) {
    UIStackView *row = UZHStack(6);
    UILabel *k = UZLabel(key, [UZFontToken caption:12], [UZColorToken textTertiary]);
    UILabel *v = UZLabel(value, [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium],
                         [UZColorToken textSecondary]);
    v.textAlignment = NSTextAlignmentRight;
    [row addArrangedSubview:k];
    [row addArrangedSubview:v];
    [k setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    return row;
}

UILabel *UZCardTitle(NSString *text) {
    return UZLabel(text, [UZFontToken body:12 weight:UIFontWeightSemibold], [UZColorToken textTertiary]);
}

UILabel *UZNote(id text) {
    return UZLabel(text, [UZFontToken caption:11], [UZColorToken textTertiary]);
}

void UZPin(UIView *child, UIView *parent, CGFloat inset) {
    // 必须先入树再激活约束，否则 anchors 没有共同祖先，NSLayoutConstraint 会直接抛异常崩溃
    if (child.superview != parent) [parent addSubview:child];
    [NSLayoutConstraint activateConstraints:@[
        [child.topAnchor constraintEqualToAnchor:parent.topAnchor constant:inset],
        [child.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:inset],
        [child.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:-inset],
        [child.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:-inset],
    ]];
}

UIView *UZSectionCard(NSString *title, UIStackView **outStack) {
    UIView *card = UZCard();
    UIStackView *inner = UZVStack(UZSpacing2);
    [card addSubview:inner];
    UZPin(inner, card, UZSpacing4);
    if (title.length) [inner addArrangedSubview:UZCardTitle(title)];
    if (outStack) *outStack = inner;
    return card;
}

#pragma mark - 玻璃质感

/// 渐变背景视图：CAGradientLayer 作为 backing layer 会自动跟随 bounds，
/// 千万不要在 layoutSubviews 里写 layer.frame = bounds —— 那会把图层挪到父视图原点 (0,0)，
/// 表现就是所有卡片叠在左上角。
@interface UZGradientView : UIView
@end
@implementation UZGradientView
+ (Class)layerClass { return CAGradientLayer.class; }
@end

void UZGlassBackground(UIView *view) {
    view.backgroundColor = [UZColorToken background];
    for (UIView *v in view.subviews) if ([v isKindOfClass:UZGradientView.class]) return;
    UZGradientView *bg = [UZGradientView new];
    bg.translatesAutoresizingMaskIntoConstraints = NO;
    bg.userInteractionEnabled = NO;
    CAGradientLayer *g = (CAGradientLayer *)bg.layer;
    g.colors = @[(__bridge id)[UZTheme mix:[UZTheme brand] white:0.93].CGColor,
                 (__bridge id)[UZColorToken background].CGColor,
                 (__bridge id)[UZTheme brandSoft].CGColor];
    g.startPoint = CGPointMake(0.1, 0.0);
    g.endPoint = CGPointMake(0.9, 1.0);
    g.locations = @[@0.0, @0.55, @1.0];
    [view insertSubview:bg atIndex:0];
    [NSLayoutConstraint activateConstraints:@[
        [bg.topAnchor constraintEqualToAnchor:view.topAnchor],
        [bg.leadingAnchor constraintEqualToAnchor:view.leadingAnchor],
        [bg.trailingAnchor constraintEqualToAnchor:view.trailingAnchor],
        [bg.bottomAnchor constraintEqualToAnchor:view.bottomAnchor]]];
}

static UIView *MakeGradient(NSArray *colors, CGPoint start, CGPoint end, CGFloat radius) {
    UZGradientView *v = [UZGradientView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *g = (CAGradientLayer *)v.layer;
    g.colors = colors;
    g.startPoint = start;
    g.endPoint = end;
    v.layer.cornerRadius = radius;
    v.layer.masksToBounds = YES;
    return v;
}

UIView *UZHero(void) {
    UIView *v = MakeGradient(@[(__bridge id)[UIColor colorWithRed:0.30 green:0.28 blue:0.74 alpha:1].CGColor,
                               (__bridge id)[UIColor colorWithRed:0.25 green:0.59 blue:0.82 alpha:1].CGColor,
                               (__bridge id)[UIColor colorWithRed:0.24 green:0.75 blue:0.75 alpha:1].CGColor],
                             CGPointMake(0, 0), CGPointMake(1, 1), 26);
    v.layer.masksToBounds = YES;
    return v;
}

UIView *UZGlass(void) {
    UIView *v = MakeGradient(@[(__bridge id)[UIColor colorWithWhite:1 alpha:0.80].CGColor,
                               (__bridge id)[UIColor colorWithWhite:1 alpha:0.52].CGColor],
                             CGPointMake(0, 0), CGPointMake(1, 1), 22);
    v.layer.borderWidth = 1;
    v.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.85].CGColor;
    v.layer.shadowColor = [UIColor colorWithRed:0.28 green:0.24 blue:0.59 alpha:0.18].CGColor;
    v.layer.shadowOffset = CGSizeMake(0, 12);
    v.layer.shadowRadius = 30;
    v.layer.shadowOpacity = 1;
    v.layer.masksToBounds = NO;
    return v;
}

UILabel *UZGroupHeader(NSString *text) {
    UILabel *l = UZLabel(text.uppercaseString, [UZFontToken body:11.5 weight:UIFontWeightSemibold],
                         [UZColorToken textSecondary]);
    l.numberOfLines = 1;
    return l;
}

UIControl *UZBento(NSString *title, NSString *sub, NSString *symbol, UIColor *tint, BOOL wide) {
    UIControl *c = [UIControl new];
    c.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *bg = UZGlass();
    bg.userInteractionEnabled = NO;
    [c addSubview:bg];
    UZPin(bg, c, 0);
    c.layer.cornerRadius = 22;

    UIView *ico = [UIView new];
    ico.translatesAutoresizingMaskIntoConstraints = NO;
    ico.backgroundColor = [tint colorWithAlphaComponent:0.15];
    ico.layer.cornerRadius = 12;
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    iv.tintColor = tint;
    [ico addSubview:iv];
    [NSLayoutConstraint activateConstraints:@[
        [iv.centerXAnchor constraintEqualToAnchor:ico.centerXAnchor],
        [iv.centerYAnchor constraintEqualToAnchor:ico.centerYAnchor],
        [iv.widthAnchor constraintEqualToConstant:19],
        [iv.heightAnchor constraintEqualToConstant:19]]];

    UILabel *t = UZLabel(title, [UZFontToken body:14 weight:UIFontWeightSemibold], [UZColorToken textPrimary]);
    [c addSubview:ico];
    [c addSubview:t];

    NSMutableArray *cons = [NSMutableArray arrayWithArray:@[
        [ico.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
        [ico.topAnchor constraintEqualToAnchor:c.topAnchor constant:14],
        [ico.widthAnchor constraintEqualToConstant:38],
        [ico.heightAnchor constraintEqualToConstant:38],
        [t.leadingAnchor constraintEqualToAnchor:ico.trailingAnchor constant:10],
        [t.centerYAnchor constraintEqualToAnchor:ico.centerYAnchor],
        [t.trailingAnchor constraintLessThanOrEqualToAnchor:c.trailingAnchor constant:-12],
        ]];
    CGFloat fixedH = wide ? 74 : 68;
    [c.heightAnchor constraintEqualToConstant:fixedH].active = YES;

    if (sub.length && wide) {
        UILabel *s = UZLabel(sub, [UZFontToken caption:11], [UZColorToken textTertiary]);
        s.numberOfLines = 1;
        [c addSubview:s];
        [cons addObjectsFromArray:@[
            [s.leadingAnchor constraintEqualToAnchor:t.leadingAnchor],
            [s.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:2]]];
    }
    [NSLayoutConstraint activateConstraints:cons];
    return c;
}

UIView *UZInfoTile(NSString *label, NSString *value, NSString *unit, NSString *foot,
                   UIColor *tint, BOOL wide) {
    UIView *card = UZGlass();
    UIStackView *col = UZVStack(3);

    UIStackView *head = UZHStack(6);
    UIView *dot = [UIView new];
    dot.translatesAutoresizingMaskIntoConstraints = NO;
    dot.backgroundColor = tint;
    dot.layer.cornerRadius = 3;
    [dot.widthAnchor constraintEqualToConstant:6].active = YES;
    [dot.heightAnchor constraintEqualToConstant:6].active = YES;
    [head addArrangedSubview:dot];
    UILabel *lbl = UZLabel(label, [UZFontToken caption:11], [UZColorToken textSecondary]);
    lbl.numberOfLines = 1;
    [head addArrangedSubview:lbl];
    [col addArrangedSubview:head];

    UIStackView *val = UZHStack(3);
    val.alignment = UIStackViewAlignmentLastBaseline;
    UILabel *v = UZLabel(value, [UZFontToken metricNumber:24 weight:UIFontWeightBold],
                         [UZColorToken textPrimary]);
    v.numberOfLines = 1;
    v.adjustsFontSizeToFitWidth = YES;
    v.minimumScaleFactor = 0.6;
    [val addArrangedSubview:v];
    if (unit.length) {
        [val addArrangedSubview:UZLabel(unit, [UZFontToken caption:11], [UZColorToken textTertiary])];
    }
    [col addArrangedSubview:val];
    if (foot.length) {
        UILabel *ft = UZLabel(foot, [UZFontToken caption:10.5], [UZColorToken textTertiary]);
        ft.numberOfLines = 1;
        ft.adjustsFontSizeToFitWidth = YES;
        [col addArrangedSubview:ft];
    }

    [card.heightAnchor constraintEqualToConstant:96].active = YES;
    UZPin(col, card, 14);
    return card;
}
