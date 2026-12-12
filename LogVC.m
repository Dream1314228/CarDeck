#import "LogVC.h"
#import "CCLog.h"

static UIColor *LBg(void)     { return [UIColor colorWithRed:0.051 green:0.043 blue:0.102 alpha:1]; }
static UIColor *LCard(void)   { return [UIColor colorWithRed:0.098 green:0.082 blue:0.169 alpha:1]; }
static UIColor *LField(void)  { return [UIColor colorWithRed:0.133 green:0.106 blue:0.220 alpha:1]; }
static UIColor *LText(void)   { return [UIColor colorWithWhite:0.96 alpha:1]; }
static UIColor *LDim(void)    { return [UIColor colorWithWhite:0.62 alpha:1]; }
static UIColor *LAccent(void) { return [UIColor colorWithRed:0.643 green:0.451 blue:0.988 alpha:1]; }

static UIFont *LNum(CGFloat s, UIFontWeight w) {
    return [UIFont monospacedDigitSystemFontOfSize:s weight:w];
}

@implementation LogVC {
    UIStackView *_col;
    UITextField *_tfElec;
    UITextField *_tfFuel;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = LBg();
    self.title = @"账本";

    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = LBg();
    ap.shadowColor = UIColor.clearColor;
    ap.titleTextAttributes = @{NSForegroundColorAttributeName: LText(),
                               NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]};
    self.navigationController.navigationBar.standardAppearance = ap;
    self.navigationController.navigationBar.scrollEdgeAppearance = ap;
    self.navigationController.navigationBar.tintColor = LAccent();
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"关闭" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(close)];

    UIScrollView *sc = [UIScrollView new];
    sc.alwaysBounceVertical = YES;
    sc.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:sc];
    [NSLayoutConstraint activateConstraints:@[
        [sc.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [sc.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [sc.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [sc.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];

    _col = [UIStackView new];
    _col.axis = UILayoutConstraintAxisVertical;
    _col.spacing = 14;
    _col.translatesAutoresizingMaskIntoConstraints = NO;
    [sc addSubview:_col];
    [NSLayoutConstraint activateConstraints:@[
        [_col.topAnchor constraintEqualToAnchor:sc.topAnchor constant:14],
        [_col.leadingAnchor constraintEqualToAnchor:sc.leadingAnchor constant:16],
        [_col.trailingAnchor constraintEqualToAnchor:sc.trailingAnchor constant:-16],
        [_col.bottomAnchor constraintEqualToAnchor:sc.bottomAnchor constant:-24],
        [_col.widthAnchor constraintEqualToAnchor:sc.widthAnchor constant:-32]]];

    [self build];
}

- (void)close {
    if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
    else [self.navigationController popViewControllerAnimated:YES];
}

#pragma mark - 组件

- (UIView *)cardWith:(NSArray<UIView *> *)views {
    UIView *box = [UIView new];
    box.backgroundColor = LCard();
    box.layer.cornerRadius = 16;
    UIStackView *v = [[UIStackView alloc] initWithArrangedSubviews:views];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 12;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:box.topAnchor constant:16],
        [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:16],
        [v.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-16],
        [v.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-16]]];
    return box;
}

- (UILabel *)label:(NSString *)t size:(CGFloat)s color:(UIColor *)c weight:(UIFontWeight)w {
    UILabel *l = [UILabel new];
    l.text = t;
    l.textColor = c;
    l.font = [UIFont systemFontOfSize:s weight:w];
    l.numberOfLines = 0;
    return l;
}

- (UILabel *)numLabel:(NSString *)t size:(CGFloat)s color:(UIColor *)c {
    UILabel *l = [self label:t size:s color:c weight:UIFontWeightSemibold];
    l.font = LNum(s, UIFontWeightSemibold);
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.7;
    return l;
}

- (UIView *)statCell:(NSString *)value caption:(NSString *)cap {
    UIStackView *v = [UIStackView new];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 4;
    UILabel *val = [self numLabel:value size:19 color:LText()];
    UILabel *l = [self label:cap size:11.5 color:LDim() weight:UIFontWeightRegular];
    [v addArrangedSubview:val];
    [v addArrangedSubview:l];
    return v;
}

- (UIView *)divider {
    UIView *d = [UIView new];
    d.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    [d.heightAnchor constraintEqualToConstant:1].active = YES;
    return d;
}

#pragma mark - 内容

- (void)build {
    NSDictionary *sum = [CCLog summary];
    NSArray *recs = [CCLog records];

    if (![sum[@"ok"] boolValue]) {
        // 空状态：说原因 + 给下一步
        UILabel *t = [self label:@"还没攒够两次记录" size:16 color:LText() weight:UIFontWeightMedium];
        UILabel *why = [self label:[NSString stringWithFormat:
            @"每次打开 App 会自动记下电量、油量、总里程。开一段路再回来，攒够两笔（里程不同）就能算电耗、油耗和每公里成本。现在有 %lu 笔。",
            (unsigned long)recs.count]
                            size:13 color:LDim() weight:UIFontWeightRegular];
        UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
        [ok setTitle:@"好，先跑一段" forState:UIControlStateNormal];
        [ok setTitleColor:LBg() forState:UIControlStateNormal];
        ok.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        ok.backgroundColor = LAccent();
        ok.layer.cornerRadius = 12;
        [ok.heightAnchor constraintEqualToConstant:44].active = YES;
        [ok addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [ok addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchDown];
        [ok addTarget:self action:@selector(release:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [_col addArrangedSubview:[self cardWith:@[t, why, ok]]];
    } else {
        double km = [sum[@"km"] doubleValue];
        UIStackView *stats = [UIStackView new];
        stats.axis = UILayoutConstraintAxisHorizontal;
        stats.distribution = UIStackViewDistributionFillEqually;
        stats.spacing = 8;
        [stats addArrangedSubview:[self statCell:[NSString stringWithFormat:@"￥%.2f", [sum[@"costPerKm"] doubleValue]]
                                        caption:@"每公里成本"]];
        [stats addArrangedSubview:[self statCell:[NSString stringWithFormat:@"%.1f", [sum[@"kwh100"] doubleValue]]
                                        caption:@"kWh/100km"]];
        [stats addArrangedSubview:[self statCell:[NSString stringWithFormat:@"%.1f", [sum[@"l100"] doubleValue]]
                                        caption:@"L/100km"]];

        NSString *detail = [NSString stringWithFormat:
            @"累计 %.0f km · 电 %.1f kWh · 油 %.1f L · 合计 ￥%.0f，%lu 段行程",
            km, [sum[@"kwh"] doubleValue], [sum[@"liters"] doubleValue],
            [sum[@"cost"] doubleValue], (unsigned long)[sum[@"intervals"] integerValue]];
        UILabel *d = [self label:detail size:12.5 color:LDim() weight:UIFontWeightRegular];

        UILabel *note = [self label:@"中途充过电或加过油的那一段按 0 计，不拉低平均值"
                            size:11.5 color:LDim() weight:UIFontWeightRegular];
        [_col addArrangedSubview:[self cardWith:@[stats, [self divider], d, note]]];
    }

    // 单价
    _tfElec = [self fieldText:[NSString stringWithFormat:@"%.2f", [CCLog elecPrice]]];
    _tfFuel = [self fieldText:[NSString stringWithFormat:@"%.2f", [CCLog fuelPrice]]];
    UIStackView *priceRow = [UIStackView new];
    priceRow.axis = UILayoutConstraintAxisHorizontal;
    priceRow.spacing = 10;
    [priceRow addArrangedSubview:[self fieldBox:@"电价 元/kWh" field:_tfElec]];
    [priceRow addArrangedSubview:[self fieldBox:@"油价 元/L" field:_tfFuel]];

    UIButton *save = [UIButton buttonWithType:UIButtonTypeSystem];
    [save setTitle:@"保存单价" forState:UIControlStateNormal];
    [save setTitleColor:LText() forState:UIControlStateNormal];
    save.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    save.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
    save.layer.cornerRadius = 12;
    [save.heightAnchor constraintEqualToConstant:44].active = YES;
    [save addTarget:self action:@selector(savePrices) forControlEvents:UIControlEventTouchUpInside];
    [save addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchDown];
    [save addTarget:self action:@selector(release:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    UILabel *cap = [self label:@"成本按这两个单价估算；油价每次联网后会自动更新，手填的优先"
                        size:11.5 color:LDim() weight:UIFontWeightRegular];
    [_col addArrangedSubview:[self cardWith:@[priceRow, save, cap]]];

    [_col addArrangedSubview:[self label:@"最近记录" size:13 color:LDim() weight:UIFontWeightMedium]];

    if (!recs.count) {
        [_col addArrangedSubview:[self cardWith:@[[self label:@"还没有记录" size:13 color:LDim() weight:UIFontWeightRegular]]]];
        return;
    }
    NSArray *shown = recs.count > 20 ? [recs subarrayWithRange:NSMakeRange(0, 20)] : recs;
    NSMutableArray *rows = [NSMutableArray array];
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"MM-dd HH:mm";
    for (NSUInteger i = 0; i < shown.count; i++) {
        NSDictionary *r = shown[i];
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:[r[@"t"] doubleValue]];
        NSString *left = [df stringFromDate:date];
        NSString *right;
        if (i + 1 < shown.count) {
            double dkm = [r[@"odo"] doubleValue] - [shown[i + 1][@"odo"] doubleValue];
            right = [NSString stringWithFormat:@"%@ km ·%@%% · %@ L",
                     [self n:[r[@"odo"] doubleValue] d:0], [self n:[r[@"soc"] doubleValue] d:0],
                     [self n:[r[@"oil"] doubleValue] d:1]];
            (void)dkm;
        } else {
            right = [NSString stringWithFormat:@"%@ km ·%@%% · %@ L",
                     [self n:[r[@"odo"] doubleValue] d:0], [self n:[r[@"soc"] doubleValue] d:0],
                     [self n:[r[@"oil"] doubleValue] d:1]];
        }
        [_col addArrangedSubview:[self rowLeft:left right:right]];
        if (i < shown.count - 1) [_col addArrangedSubview:[self hairline]];
    }
    (void)rows;
}

- (NSString *)n:(double)v d:(int)d {
    NSNumberFormatter *f = [NSNumberFormatter new];
    f.numberStyle = NSNumberFormatterDecimalStyle;
    f.minimumFractionDigits = d;
    f.maximumFractionDigits = d;
    f.usesGroupingSeparator = NO;
    return [f stringFromNumber:@(v)] ?: @"—";
}

- (UITextField *)fieldText:(NSString *)v {
    UITextField *t = [UITextField new];
    t.text = v;
    t.textColor = LText();
    t.font = LNum(15, UIFontWeightRegular);
    t.keyboardType = UIKeyboardTypeDecimalPad;
    t.backgroundColor = LField();
    t.layer.cornerRadius = 8;
    t.textAlignment = NSTextAlignmentCenter;
    t.translatesAutoresizingMaskIntoConstraints = NO;
    [t.heightAnchor constraintEqualToConstant:44].active = YES;
    return t;
}

- (UIView *)fieldBox:(NSString *)cap field:(UITextField *)tf {
    UIStackView *v = [UIStackView new];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 6;
    [v addArrangedSubview:[self label:cap size:11.5 color:LDim() weight:UIFontWeightRegular]];
    [v addArrangedSubview:tf];
    return v;
}

- (UIView *)rowLeft:(NSString *)left right:(NSString *)right {
    UIView *box = [UIView new];
    box.backgroundColor = LCard();
    box.layer.cornerRadius = 12;

    UILabel *l = [self label:left size:12.5 color:LDim() weight:UIFontWeightRegular];
    UILabel *r = [self label:right size:13 color:LText() weight:UIFontWeightRegular];
    r.font = LNum(13, UIFontWeightRegular);
    r.textAlignment = NSTextAlignmentRight;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    r.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:l];
    [box addSubview:r];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [l.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
        [r.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [r.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
        [r.leadingAnchor constraintGreaterThanOrEqualToAnchor:l.trailingAnchor constant:8],
        [box.heightAnchor constraintEqualToConstant:46]]];
    [l setContentCompressionResistancePriority:749 forAxis:UILayoutConstraintAxisHorizontal];
    return box;
}

- (UIView *)hairline {
    UIView *d = [UIView new];
    d.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    [d.heightAnchor constraintEqualToConstant:1].active = YES;
    return d;
}

- (void)savePrices {
    [self.view endEditing:YES];
    [CCLog setElecPrice:_tfElec.text.doubleValue fuelPrice:_tfFuel.text.doubleValue];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"单价已保存"
                                                              message:@"下次进这个页按新单价重算"
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
    [self rebuild];
}

- (void)rebuild {
    for (UIView *v in _col.arrangedSubviews) [v removeFromSuperview];
    [self build];
}

- (void)press:(UIButton *)b {
    [UIView animateWithDuration:0.12 animations:^{ b.transform = CGAffineTransformMakeScale(0.96, 0.96); }];
}

- (void)release:(UIButton *)b {
    [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0.5
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        b.transform = CGAffineTransformIdentity;
    } completion:nil];
}

@end
