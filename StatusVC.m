#import "StatusVC.h"
#import "CCAPI.h"
#import "CCEstimator.h"
#import "CCChart.h"
#import "DataVC.h"

static UIColor *SBg(void)     { return [UIColor colorWithRed:0.051 green:0.043 blue:0.102 alpha:1]; }
static UIColor *SCard(void)   { return [UIColor colorWithRed:0.098 green:0.082 blue:0.169 alpha:1]; }
static UIColor *SText(void)   { return [UIColor colorWithWhite:0.96 alpha:1]; }
static UIColor *SDim(void)    { return [UIColor colorWithWhite:0.62 alpha:1]; }
static UIColor *SAccent(void) { return [UIColor colorWithRed:0.643 green:0.451 blue:0.988 alpha:1]; }
static UIColor *SWarn(void)   { return [UIColor colorWithRed:0.984 green:0.573 blue:0.235 alpha:1]; }
static UIColor *SOk(void)     { return [UIColor colorWithRed:0.204 green:0.827 blue:0.600 alpha:1]; }

@implementation StatusVC {
    UIScrollView *_scroll;
    UIStackView *_col;
    NSTimer *_timer;
    NSMutableArray<UIView *> *_skeletons;
    NSDictionary *_lastData, *_lastLoc, *_lastDetail;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SBg();
    self.title = @"车况";

    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = SBg();
    ap.shadowColor = UIColor.clearColor;
    ap.titleTextAttributes = @{NSForegroundColorAttributeName: SText(),
                               NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]};
    self.navigationController.navigationBar.standardAppearance = ap;
    self.navigationController.navigationBar.scrollEdgeAppearance = ap;
    self.navigationController.navigationBar.tintColor = SAccent();
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"设置" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(openSettings)],
        [[UIBarButtonItem alloc] initWithTitle:@"数据" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(openData)]];


    _scroll = [UIScrollView new];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];
    [NSLayoutConstraint activateConstraints:@[
        [_scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];

    UIRefreshControl *rc = [UIRefreshControl new];
    [rc addTarget:self action:@selector(load) forControlEvents:UIControlEventValueChanged];
    _scroll.refreshControl = rc;

    _col = [[UIStackView alloc] init];
    _col.axis = UILayoutConstraintAxisVertical;
    _col.spacing = 12;
    _col.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_col];
    [NSLayoutConstraint activateConstraints:@[
        [_col.topAnchor constraintEqualToAnchor:_scroll.topAnchor constant:12],
        [_col.leadingAnchor constraintEqualToAnchor:_scroll.leadingAnchor constant:14],
        [_col.trailingAnchor constraintEqualToAnchor:_scroll.trailingAnchor constant:-14],
        [_col.bottomAnchor constraintEqualToAnchor:_scroll.bottomAnchor constant:-28],
        [_col.widthAnchor constraintEqualToAnchor:_scroll.widthAnchor constant:-28]]];

    [self showSkeleton];
    [self load];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(load)
                                                 name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!_timer) _timer = [NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(load)
                                                         userInfo:nil repeats:YES];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_timer invalidate]; _timer = nil;
}

- (void)openSettings {
    Class c = NSClassFromString(@"SettingsVC");
    if (!c) return;
    // 设置页自己带「关闭」按钮，必须模态弹出，push 进去就退不出来
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:
                                   (UIViewController *)[c new]];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)openData {
    DataVC *vc = [DataVC new];
    vc.data = _lastData; vc.loc = _lastLoc; vc.detail = _lastDetail;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)load {
    __weak typeof(self) w = self;
    [CCAPI fetchAll:^(NSDictionary *data, NSDictionary *loc, NSDictionary *detail, BOOL online, NSError *error) {
        StatusVC *s = w; if (!s) return;
        [s->_scroll.refreshControl endRefreshing];
        if (error && !data) { [s fail:error.localizedDescription]; return; }
        [CCEstimator recordSample:data];
        [CCAPI fetchPrices:^(double oil, double power, NSString *source) {
            StatusVC *s2 = w; if (!s2) return;
            [s2 render:data loc:loc detail:detail online:online oil:oil power:power source:source];
        }];
    }];
}

- (void)fail:(NSString *)msg {
    [self clearColumn];
    UIView *box = [UIView new];
    box.backgroundColor = SCard();
    box.layer.cornerRadius = 16;

    UILabel *l = [UILabel new];
    l.text = @"没拉到车况数据";
    l.textColor = SText();
    l.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    l.textAlignment = NSTextAlignmentCenter;

    UILabel *why = [UILabel new];
    why.text = msg.length ? msg : @"网络或 token 可能过期";
    why.textColor = SDim();
    why.font = [UIFont systemFontOfSize:13];
    why.numberOfLines = 0;
    why.textAlignment = NSTextAlignmentCenter;

    UIButton *retry = [UIButton buttonWithType:UIButtonTypeSystem];
    [retry setTitle:@"重新拉取" forState:UIControlStateNormal];
    retry.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [retry setTitleColor:[UIColor colorWithWhite:0.06 alpha:1] forState:UIControlStateNormal];
    retry.backgroundColor = SAccent();
    retry.layer.cornerRadius = 12;
    [retry.heightAnchor constraintEqualToConstant:44].active = YES;
    [retry addTarget:self action:@selector(load) forControlEvents:UIControlEventTouchUpInside];
    [retry addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchDown];
    [retry addTarget:self action:@selector(release:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    UIStackView *v = [[UIStackView alloc] initWithArrangedSubviews:@[l, why, retry]];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 12;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:box.topAnchor constant:26],
        [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:18],
        [v.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-18],
        [v.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-26]]];
    [_col addArrangedSubview:box];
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

- (void)clearColumn {
    for (UIView *v in _skeletons) [v.layer removeAllAnimations];
    _skeletons = nil;
    [_col.arrangedSubviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
}

#pragma mark - 骨架屏

- (void)showSkeleton {
    [self clearColumn];
    if (!_skeletons) _skeletons = [NSMutableArray array];
    NSArray *heights = @[@246, @188, @248, @200];

    for (NSNumber *h in heights) {
        UIView *box = [UIView new];
        box.backgroundColor = SCard();
        box.layer.cornerRadius = 16;

        UIStackView *v = [[UIStackView alloc] init];
        v.axis = UILayoutConstraintAxisVertical;
        v.spacing = 12;
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [box addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [box.heightAnchor constraintEqualToConstant:[h doubleValue]],
            [v.topAnchor constraintEqualToAnchor:box.topAnchor constant:16],
            [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:16],
            [v.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-16],
            [v.bottomAnchor constraintLessThanOrEqualToAnchor:box.bottomAnchor constant:-16]]];

        BOOL first = [h isEqual:heights.firstObject];
        for (NSNumber *w in (first ? @[@0.32, @0.55, @0.4, @0.7] : @[@0.3, @0.9, @0.75, @0.6])) {
            UIView *bar = [UIView new];
            bar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
            bar.layer.cornerRadius = 5;

            UIView *wrap = [UIView new];
            [wrap addSubview:bar];
            bar.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [bar.topAnchor constraintEqualToAnchor:wrap.topAnchor],
                [bar.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
                [bar.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
                [bar.widthAnchor constraintEqualToAnchor:wrap.widthAnchor multiplier:[w doubleValue]],
                [bar.heightAnchor constraintEqualToConstant:(first ? 18 : 12)]]];
            [v addArrangedSubview:wrap];

            if (!UIAccessibilityIsReduceMotionEnabled()) {
                CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
                pulse.fromValue = @0.45; pulse.toValue = @1;
                pulse.duration = 1.1;
                pulse.autoreverses = YES;
                pulse.repeatCount = HUGE_VALF;
                pulse.beginTime = CACurrentMediaTime() + [v.arrangedSubviews indexOfObject:wrap] * 0.08;
                [bar.layer addAnimation:pulse forKey:@"shimmer"];
            }
        }
        [_skeletons addObject:box];
        [_col addArrangedSubview:box];
    }
}

#pragma mark - 卡片

- (UIView *)card:(NSString *)title chart:(UIView *)chart rows:(NSArray *)rows {
    UIView *box = [UIView new];
    box.backgroundColor = SCard();
    box.layer.cornerRadius = 16;

    UIStackView *v = [[UIStackView alloc] init];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 7;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:box.topAnchor constant:13],
        [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:15],
        [v.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-15],
        [v.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-13]]];

    if (title.length) {
        UILabel *t = [UILabel new];
        t.text = title;
        t.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
        t.textColor = SAccent();
        [v addArrangedSubview:t];
    }
    if (chart) {
        [chart.heightAnchor constraintEqualToConstant:chart.intrinsicContentSize.height].active = YES;
        [v addArrangedSubview:chart];
        [v setCustomSpacing:10 afterView:chart];
    }
    for (NSArray *r in rows) {
        if (r.count < 2) continue;
        UILabel *k = [UILabel new];
        k.text = r[0];
        k.font = [UIFont systemFontOfSize:12.5];
        k.textColor = SDim();
        [k setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

        UILabel *val = [UILabel new];
        val.text = [r[1] description];
        val.textAlignment = NSTextAlignmentRight;
        val.numberOfLines = 0;
        NSInteger tone = r.count > 2 ? [r[2] integerValue] : 0;
        UIColor *c = SText();
        if (tone == 1) c = SAccent();
        else if (tone == 2) c = SWarn();
        else if (tone == 3) c = SOk();
        val.textColor = c;
        val.font = [UIFont monospacedDigitSystemFontOfSize:tone == 1 ? 19 : 13.5
                                                    weight:tone == 1 ? UIFontWeightSemibold : UIFontWeightRegular];

        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[k, val]];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.spacing = 10;
        row.alignment = UIStackViewAlignmentTop;
        [v addArrangedSubview:row];
    }
    return box;
}

- (NSString *)onOff:(id)v on:(NSString *)a off:(NSString *)b {
    double d = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
    return d != 0 ? a : b;
}
- (NSString *)num:(id)v digits:(int)d {
    if (![v respondsToSelector:@selector(doubleValue)]) return @"—";
    return [NSString stringWithFormat:[NSString stringWithFormat:@"%%.%df", d], [v doubleValue]];
}
- (NSString *)pct:(id)v { return [NSString stringWithFormat:@"%@%%", [self num:v digits:0]]; }

#pragma mark - 双环

- (UIView *)ringsSOC:(double)soc soh:(double)soh {
    UIView *box = [UIView new];
    CCRing *r1 = [CCRing new];
    r1.translatesAutoresizingMaskIntoConstraints = NO;
    r1.progress = soc / 100.0;
    r1.value = [NSString stringWithFormat:@"%.0f%%", soc];
    r1.caption = @"电量";
    r1.tint = SAccent();

    CCRing *r2 = [CCRing new];
    r2.translatesAutoresizingMaskIntoConstraints = NO;
    r2.progress = soh > 0 ? soh / 100.0 : 0;
    r2.value = soh > 0 ? [NSString stringWithFormat:@"%.0f", soh] : @"—";
    r2.caption = @"电池健康";
    r2.tint = soh >= 90 ? SOk() : (soh >= 80 ? SWarn() : [UIColor systemRedColor]);

    [box addSubview:r1]; [box addSubview:r2];
    [NSLayoutConstraint activateConstraints:@[
        [box.heightAnchor constraintEqualToConstant:132],
        [r1.topAnchor constraintEqualToAnchor:box.topAnchor],
        [r1.bottomAnchor constraintEqualToAnchor:box.bottomAnchor],
        [r1.leadingAnchor constraintEqualToAnchor:box.leadingAnchor],
        [r2.topAnchor constraintEqualToAnchor:box.topAnchor],
        [r2.bottomAnchor constraintEqualToAnchor:box.bottomAnchor],
        [r2.leadingAnchor constraintEqualToAnchor:r1.trailingAnchor constant:8],
        [r2.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
        [r2.widthAnchor constraintEqualToAnchor:r1.widthAnchor]]];
    return box;
}

#pragma mark - 渲染

- (void)render:(NSDictionary *)d loc:(NSDictionary *)loc detail:(NSDictionary *)detail
        online:(BOOL)online oil:(double)oil power:(double)power source:(NSString *)source {
    _lastData = d; _lastLoc = loc; _lastDetail = detail;
    BOOL hadSkeleton = _skeletons.count > 0;
    [self clearColumn];
    if (hadSkeleton) {
        UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [g impactOccurred];
    }

    NSString *name = detail[@"carName"] ?: @"我的车";
    NSString *model = detail[@"confName"] ?: @"";
    NSString *vin = d[@"vin"] ?: detail[@"vin"] ?: @"";
    NSInteger fresh = [CCEstimator freshnessSeconds:d];
    NSString *freshText = fresh < 0 ? @"—"
        : (fresh < 90 ? @"实时" : (fresh < 3600 ? [NSString stringWithFormat:@"%ld 分钟前", (long)(fresh / 60)]
                                                : [NSString stringWithFormat:@"%ld 小时前", (long)(fresh / 3600)]));

    // ---- 顶部：双环
    NSDictionary *sohInfo = [CCEstimator batterySOH:d];
    double soc = [self num:d[@"socDsp"] digits:0].doubleValue;

    double soh = sohInfo ? [sohInfo[@"soh"] doubleValue] : 0;
    NSString *conf = sohInfo[@"confidence"] ?: @"";

    [_col addArrangedSubview:[self card:name
                                  chart:[self ringsSOC:soc soh:soh]
                                   rows:@[
        @[@"在线", online ? @"已连接" : @"离线", online ? @3 : @2],
        @[@"车型", model.length ? model : @"—"],
        @[@"SOH 置信度", conf.length ? conf : @"—"],
        @[@"数据", freshText, fresh < 90 ? @3 : @2],
        @[@"位置", loc[@"address"] ?: @"—"]]]];

    // ---- 续航
    NSDictionary *fuel = [CCEstimator fuel:d];
    NSDictionary *rg = [CCEstimator range:d];
    if (fuel && rg) {
        CCBars *bars = [CCBars new];
        bars.values = @[rg[@"oilMile"] ?: @0, rg[@"powerMile"] ?: @0];
        bars.labels = @[@"油续航", @"电续航"];
        bars.colors = @[@0, @1];
        bars.unit = @"km";
        [_col addArrangedSubview:[self card:@"续航" chart:bars rows:@[
            @[@"综合续航", [NSString stringWithFormat:@"%@ km", [self num:rg[@"totalMile"] digits:0]], @1],
            @[@"油量（估）", [NSString stringWithFormat:@"%@ L（%@ ~ %@）",
                          [self num:fuel[@"liters"] digits:1],
                          [self num:fuel[@"lo"] digits:1],
                          [self num:fuel[@"hi"] digits:1]]],
            @[@"三源对照", fuel[@"compare"] ?: @"—"],
            @[@"油量口径", fuel[@"confidence"]],
            @[@"百公里油耗（估）", [NSString stringWithFormat:@"%@ L/100km", [self num:fuel[@"consUsed"] digits:1]]],
            @[@"电量 / 剩余电量", [NSString stringWithFormat:@"%@ / %@ kWh",
                              [self pct:d[@"socDsp"]],
                              [self num:rg[@"kwhLeft"] digits:1]]]]]];
    }

    // ---- 电池单体折线
    NSDictionary *bp = [CCEstimator batteryPack:d];
    if (bp) {
        NSArray *groups = d[@"nevChargeSystemVoltageDtoList"];
        NSMutableArray *cells = [NSMutableArray array];
        if ([groups isKindOfClass:NSArray.class]) {
            for (NSDictionary *g in groups) {
                NSArray *arr = g[@"batteryVoltage"];
                if ([arr isKindOfClass:NSArray.class]) [cells addObjectsFromArray:arr];
            }
        }
        CCLine *line = [CCLine new];
        line.values = cells;
        line.unit = @"单体电压 V";
        line.leftLabel = @"第 1 节";
        line.rightLabel = [NSString stringWithFormat:@"第 %lu 节", (unsigned long)cells.count];
        NSArray *outs = bp[@"outlierText"] ? nil : nil;
        (void)outs;
        // 高亮最偏离中位数的单体
        double med = [bp[@"median"] doubleValue];
        NSInteger hi = -1; double best = 0;
        for (NSInteger i = 0; i < (NSInteger)cells.count; i++) {
            double dev = fabs([cells[i] doubleValue] - med);
            if (dev > best) { best = dev; hi = i; }
        }
        line.highlightIndex = best * 1000 > 20 ? hi : -1;

    // ---- 充电（枪 / 功率 / 电压电流 / 剩余）
    NSDictionary *chg = [CCEstimator charging:d];
    if (chg && [chg[@"hasAny"] boolValue]) {
        double kw = [chg[@"powerKw"] doubleValue], kwMax = [chg[@"powerMaxKw"] doubleValue];
        double volt = [chg[@"volt"] doubleValue], amp = [chg[@"amp"] doubleValue];
        double limit = [chg[@"limit"] doubleValue], mins = [chg[@"mins"] doubleValue];
        BOOL on = [chg[@"charging"] boolValue];
        NSString *pw = kw > 0.05
            ? [NSString stringWithFormat:@"%@ kW%@", [self num:@(kw) digits:2],
               kwMax > 0.05 ? [NSString stringWithFormat:@"（最大 %@）", [self num:@(kwMax) digits:1]] : @""]
            : @"—";
        NSString *vi = (volt > 0 || amp > 0)
            ? [NSString stringWithFormat:@"%@ V / %@ A", [self num:@(volt) digits:0], [self num:@(amp) digits:1]]
            : @"—";
        NSString *state = on ? @"充电中" : @"未充电";
        if (on && mins > 0) state = [NSString stringWithFormat:@"充电中 · 约 %@ 分钟", [self num:@(mins) digits:0]];
        double acVolt = [chg[@"acVolt"] doubleValue];
        BOOL gunIn = [chg[@"gunIn"] boolValue];
        NSMutableArray *rows = [NSMutableArray arrayWithArray:@[
            @[@"充电枪", chg[@"gun"], [chg[@"gunKnown"] boolValue] ? @0 : @2],
            @[@"状态", state, on ? @3 : @2],
            @[@"功率", pw, kw > 0.05 ? @3 : @0],
            @[@"电池电压 / 电流", vi],
            @[@"限流", limit > 0 ? [NSString stringWithFormat:@"%@ A", [self num:@(limit) digits:0]] : @"—"],
            @[@"充电口锁", chg[@"lock"]]]];
        if (acVolt > 0) [rows insertObject:@[@"市电电压", [NSString stringWithFormat:@"%@ V", [self num:@(acVolt) digits:0]]] atIndex:4];
        if (!gunIn && [chg[@"staleKw"] doubleValue] > 0.05) {
            [rows addObject:@[@"残留功率", [NSString stringWithFormat:@"%@ kW（未插枪，已忽略）",
                                        [self num:chg[@"staleKw"] digits:2]]]];
        }
        [_col addArrangedSubview:[self card:@"充电" chart:nil rows:rows]];
    }

        [_col addArrangedSubview:[self card:@"动力电池单体" chart:line rows:@[
            @[@"一致性", [NSString stringWithFormat:@"%@ / 100", [self num:bp[@"score"] digits:0]],
              [bp[@"score"] doubleValue] >= 80 ? @3 : @2],
            @[@"结论", bp[@"verdict"], [bp[@"outlierCount"] integerValue] ? @2 : @3],
            @[@"离群单体", bp[@"outlierText"], [bp[@"outlierCount"] integerValue] ? @2 : @3],
            @[@"主体压差 / 标准差", [NSString stringWithFormat:@"%@ / %@ mV",
                               [self num:bp[@"deltaMv"] digits:0], [self num:bp[@"sdMv"] digits:1]]],
            @[@"单体数 / 总压", [NSString stringWithFormat:@"%@ 节 / %@ V",
                             bp[@"count"], [self num:d[@"totalVoltage"] digits:1]]],
            @[@"电池温度", [NSString stringWithFormat:@"%@ ~ %@ ℃",
                         [self num:d[@"minTemperatureValue"] digits:0],
                         [self num:d[@"maxTemperatureValue"] digits:0]]],
            @[@"绝缘电阻", [NSString stringWithFormat:@"%@ kΩ", [self num:d[@"insulateResistance"] digits:0]]]]]];
    }

    // ---- SOH
    if (sohInfo) {
        [_col addArrangedSubview:[self card:@"电池健康度（SOH）" chart:nil rows:@[
            @[@"估算 SOH", [NSString stringWithFormat:@"%@%%", [self num:sohInfo[@"soh"] digits:0]],
              [sohInfo[@"soh"] doubleValue] >= 90 ? @3 : @2],
            @[@"电压平台偏差", [NSString stringWithFormat:@"%@ mV（期望 %@ V）",
                           [self num:sohInfo[@"platformMv"] digits:0],
                           [self num:sohInfo[@"expect"] digits:3]]],
            @[@"扣除项", sohInfo[@"basis"]],
            @[@"口径", @"一致性+离群+平台偏移加权；充电中置信度最高"]]]];
    }

    // ---- 四轮：柱状图
    NSDictionary *tr = [CCEstimator tires:d];
    if (tr) {
        NSDictionary *w = tr[@"wheels"];
        NSMutableArray *vals = [NSMutableArray array], *labs = [NSMutableArray array], *rows = [NSMutableArray array];
        for (NSString *k in @[@"lf", @"rf", @"lr", @"rr"]) {
            NSDictionary *x = w[k];
            if (![x[@"cold"] isKindOfClass:NSNumber.class]) continue;
            [vals addObject:x[@"cold"]];
            [labs addObject:x[@"name"] ?: k];
            BOOL warn = [tr[@"warnings"] containsObject:x[@"name"]];
            id warning = x[@"warning"];
            NSString *status = [warning isKindOfClass:NSNumber.class]
                ? [NSString stringWithFormat:@"返回 %@%@", warning, [warning doubleValue] != 0 ? @" · 待核实" : @""] : @"状态未知";
            [rows addObject:@[x[@"name"] ?: k,
                [NSString stringWithFormat:@"原始 %@ kPa · %@℃ · %@",
                 [self num:x[@"cold"] digits:0], [self num:x[@"temp"] digits:0], status],
                warn ? @2 : @0]];
        }
        CCBars *bars = [CCBars new];
        bars.values = vals;
        bars.labels = labs;
        bars.maxValue = 300;
        bars.unit = @"kPa";
        NSMutableArray *r = [NSMutableArray array];
        [r addObject:@[@"原压均值 / 偏差", [NSString stringWithFormat:@"%@ kPa / %@",
                                    [self num:tr[@"avgCold"] digits:0], [self num:tr[@"spread"] digits:0]]]];
        [r addObject:@[@"返回状态", tr[@"verdict"] ?: @"状态未知", @0]];
        [r addObjectsFromArray:rows];
        [_col addArrangedSubview:[self card:@"四轮（原始返回胎压）" chart:bars rows:r]];
    }

    // ---- 12V：折线
    NSDictionary *ab = [CCEstimator auxBattery:d];
    if (ab) {
        NSArray *hist = [[NSUserDefaults standardUserDefaults] arrayForKey:@"cc_v12_hist"];
        NSMutableArray *hv = [NSMutableArray array];
        for (NSDictionary *h in hist) if ([h[@"v"] isKindOfClass:NSNumber.class]) [hv addObject:h[@"v"]];
        CCLine *line = nil;
        if (hv.count >= 2) {
            line = [CCLine new];
            line.values = hv;
            line.unit = @"12V 电压 V";
            line.leftLabel = @"最早";
            line.rightLabel = @"现在";
        }
        [_col addArrangedSubview:[self card:@"12V 电瓶" chart:line rows:@[
            @[@"实测电压", [NSString stringWithFormat:@"%@ V", [self num:ab[@"voltage"] digits:1]],
              [ab[@"score"] doubleValue] >= 60 ? @3 : @2],
            @[@"折算 20℃", [NSString stringWithFormat:@"%@ V", [self num:ab[@"voltage20"] digits:2]]],
            @[@"健康度（估）", [NSString stringWithFormat:@"%@ / 100", [self num:ab[@"score"] digits:0]]],
            @[@"结论", ab[@"verdict"]],
            @[@"预计可停放", ab[@"days"]]]]];
    }

    // ---- 成本
    NSDictionary *cost = [CCEstimator cost:d oilPrice:oil powerPrice:power];
    if (cost) {
        CCBars *cb = [CCBars new];
        cb.values = @[cost[@"perKmOil"], cost[@"perKmPower"], cost[@"perKm"]];
        cb.labels = @[@"纯油/公里", @"纯电/公里", @"混合/公里"];
        cb.colors = @[@2, @3, @0];
        cb.unit = @"元";
        [_col addArrangedSubview:[self card:@"出行成本（估）" chart:cb rows:@[
            @[@"每公里综合", [NSString stringWithFormat:@"%@ 元", [self num:cost[@"perKm"] digits:2]], @1],
            @[@"92# / 电价", [NSString stringWithFormat:@"%@ 元/L · %@ 元/kWh",
                          [self num:cost[@"oilPrice"] digits:2], [self num:cost[@"powerPrice"] digits:2]]],
            @[@"价格来源", source ?: @"本地值"],
            @[@"剩余油电价值", [NSString stringWithFormat:@"%@ 元", [self num:cost[@"remainCost"] digits:0]]],
            @[@"日 / 月（40km/天）", [NSString stringWithFormat:@"%@ / %@ 元",
                                [self num:cost[@"daily"] digits:1], [self num:cost[@"monthly"] digits:0]]]]]];
    }

    // ---- 门窗
    [_col addArrangedSubview:[self card:@"门窗" chart:nil rows:@[
        @[@"左前 / 右前门", [NSString stringWithFormat:@"%@ / %@",
                        [self onOff:d[@"leftFrontDoor"] on:@"开" off:@"关"],
                        [self onOff:d[@"rightFrontDoor"] on:@"开" off:@"关"]]],
        @[@"左后 / 右后门", [NSString stringWithFormat:@"%@ / %@",
                        [self onOff:d[@"leftRearDoor"] on:@"开" off:@"关"],
                        [self onOff:d[@"rightRearDoor"] on:@"开" off:@"关"]]],
        @[@"后备箱 / 引擎盖", [NSString stringWithFormat:@"%@ / %@",
                         [self onOff:d[@"trunk"] on:@"开" off:@"关"],
                         [self onOff:d[@"hood"] on:@"开" off:@"关"]]],
        @[@"四窗", [NSString stringWithFormat:@"%@ %@ %@ %@",
                   [self onOff:d[@"diverWindow"] on:@"开" off:@"关"],
                   [self onOff:d[@"passengerWindow"] on:@"开" off:@"关"],
                   [self onOff:d[@"leftRearWindow"] on:@"开" off:@"关"],
                   [self onOff:d[@"rightRearWindow"] on:@"开" off:@"关"]]],
        @[@"天窗 / 门锁", [NSString stringWithFormat:@"%@ / %@",
                       [self onOff:d[@"sunroof"] on:@"开" off:@"关"],
                       [self onOff:d[@"leftFrontDoorLock"] on:@"开" off:@"锁"]]]]]];

    // ---- 车辆
    [_col addArrangedSubview:[self card:@"车辆状态" chart:nil rows:@[
        @[@"车速", [NSString stringWithFormat:@"%@ km/h", [self num:d[@"vehicleSpeed"] digits:0]]],
        @[@"挡位（原值）", [self num:d[@"shiftPosition"] digits:0]],
        @[@"驻车制动", [self onOff:d[@"handlebrakeStatus"] on:@"拉起" off:@"释放"]],
        @[@"发动机 / 水温", [NSString stringWithFormat:@"%@ / %@℃",
                         [self onOff:d[@"engineStatus"] on:@"运行" off:@"熄火"],
                         [self num:d[@"engineWaterTemp"] digits:0]]],
        @[@"车内 / 车外", [NSString stringWithFormat:@"%@ / %@℃",
                       [self num:d[@"vehicleTemperature"] digits:0],
                       [self num:d[@"environmentalTemp"] digits:0]]],
        @[@"空调设定", [NSString stringWithFormat:@"%@℃", [self num:d[@"airConditioningSetTemperature"] digits:0]]],
        @[@"本次点火", d[@"ignitionTime"] ?: @"—"],
        @[@"表显油耗", [NSString stringWithFormat:@"%@ L/100km", [self num:d[@"fuelConsumption100km"] digits:1]]]]]];

    // ---- 保养
    NSDictionary *mt = [CCEstimator maintenance:d];
    if (mt) {
        [_col addArrangedSubview:[self card:@"保养（估）" chart:nil rows:@[
            @[@"总里程", [NSString stringWithFormat:@"%@ km", [self num:mt[@"odo"] digits:0]]],
            @[@"下次保养", [NSString stringWithFormat:@"%@ km", [self num:mt[@"next"] digits:0]], @1],
            @[@"还差", [NSString stringWithFormat:@"%@ km（约 %@ 天）",
                    [self num:mt[@"left"] digits:0], [self num:mt[@"days"] digits:0]]]]]];
    }

    // ---- 通信
    [_col addArrangedSubview:[self card:@"通信" chart:nil rows:@[
        @[@"卫星 / 信号", [NSString stringWithFormat:@"%@ 颗 / %@ dBm",
                       [self num:d[@"satNum"] digits:0], [self num:d[@"signaIntensity"] digits:0]]],
        @[@"车机协议", [NSString stringWithFormat:@"v%@（%@）",
                    [self num:d[@"protocolVer"] digits:0], d[@"deviceType"] ?: @"—"]],
        @[@"车机上报", d[@"gpsTime"] ?: @"—"],
        @[@"服务端刷新", d[@"lastUpdatedTime"] ?: @"—"],
        @[@"VIN", vin.length ? vin : @"—"]]]];

    // ---- 口径
    [_col addArrangedSubview:[self card:@"估算口径" chart:nil rows:@[
        @[@"SOH", @"压差/标准差/离群/电压平台四项扣分"],
        @[@"油量", @"油量字段、续航反推、油箱百分比三源取中位"],
        @[@"胎压", @"原始返回 kPa，不作胎温折算；状态码待核实"],
        @[@"成本", @"油 30% + 电 70% 混合口径"],
        @[@"控车", @"本版本已屏蔽，仅作展示"]]]];
}

@end
