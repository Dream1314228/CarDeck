#import "UZHealthViewController.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZStore.h"
#import "CCEstimator.h"

static double NN(id v) { return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0; }
static BOOL On(id v) { return NN(v) != 0; }
/// 弹性占位：把左右两端顶开（默认 hugging 太高不会撑）
static UIView *Spacer(void) {
    UIView *v = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [v setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [v setContentCompressionResistancePriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    return v;
}

static NSString *UZDisplayString(id v) {
    if (!v || v == [NSNull null]) return @"—";
    if ([v isKindOfClass:NSString.class]) return v;
    return [v description];
}

/// 档位：1=P 2=R 3=N 4=D 5=S（此车未标定，遇到未知值不加戏，直接标 ?）
static NSString *UZGear(NSInteger g) {
    switch (g) {
        case 1: return @"P";
        case 2: return @"R";
        case 3: return @"N";
        case 4: return @"D";
        case 5: return @"S";
        default: return g > 0 ? [NSString stringWithFormat:@"%ld?", (long)g] : @"—";
    }
}

/// 温度：缺省/异常值一律显示 —
static NSString *UZTemp(id v) {
    double t = NN(v);
    if (!v || t <= -40.0 || t >= 100.0) return @"—";
    return [NSString stringWithFormat:@"%.0f", t];
}

@implementation UZHealthViewController

- (instancetype)initWithNibName:(NSString *)name bundle:(NSBundle *)bundle {
    self = [super initWithNibName:name bundle:bundle];
    if (self) {
        self.title = @"车况";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"车况"
                                                        image:[UIImage systemImageNamed:@"car.side"]
                                                selectedImage:[UIImage systemImageNamed:@"car.side.fill"]];
    }
    return self;
}

- (void)rebuild {
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];
    UZVehicleStatus *s = self.status;
    if (!s) {
        [self addEmptyCardWithText:@"还没有车况数据"];
        return;
    }
    NSDictionary *d = [UZStore shared].data;
    // 单卡异常不应拖垮整页：逐卡兜底，坏哪张跳过哪张（便于灰度时定位）
    #define CARD_SAFE(expr) \
        @try { expr; } @catch (NSException *e) { NSLog(@"[UZHealth] %@ 渲染失败：%@", @#expr, e.reason); }
    CARD_SAFE([self buildHero:s data:d]);
    CARD_SAFE([self buildBody:d]);
    CARD_SAFE([self buildClimate:d]);
    CARD_SAFE([self buildLights:d]);
    CARD_SAFE([self buildTires:s data:d]);
    CARD_SAFE([self buildFooter:s data:d]);
    #undef CARD_SAFE
}

#pragma mark - 顶部：速度 + 档位 / 手刹 / 发动机

- (void)buildHero:(UZVehicleStatus *)s data:(NSDictionary *)d {
    UIView *card = UZCard();
    UIStackView *col = UZVStack(UZSpacing3);

    // 第一行：名称 · 在线 · 上报时间
    UIStackView *top = UZHStack(8);
    UILabel *name = UZLabel(s.model ?: @"我的车", [UZFontToken body:15 weight:UIFontWeightSemibold],
                            [UZColorToken textPrimary]);
    UIView *dot = [UIView new];
    dot.translatesAutoresizingMaskIntoConstraints = NO;
    dot.backgroundColor = s.online ? [UZColorToken ok] : [UZColorToken textTertiary];
    dot.layer.cornerRadius = 3.5;
    [dot.widthAnchor constraintEqualToConstant:7].active = YES;
    [dot.heightAnchor constraintEqualToConstant:7].active = YES;
    UILabel *online = UZLabel(s.online ? @"在线" : @"离线", [UZFontToken caption:11],
                              s.online ? [UZColorToken ok] : [UZColorToken textTertiary]);
    UILabel *stamp = UZLabel([self stamp:s.lastUpdatedAt], [UZFontToken caption:11],
                             [UZColorToken textTertiary]);
    stamp.textAlignment = NSTextAlignmentRight;
    [top addArrangedSubview:name];
    [top addArrangedSubview:dot];
    [top addArrangedSubview:online];
    [top addArrangedSubview:Spacer()];
    [top addArrangedSubview:stamp];
    [col addArrangedSubview:top];

    // 第二行：速度
    UIStackView *mid = UZHStack(4);
    mid.alignment = UIStackViewAlignmentLastBaseline;
    [mid addArrangedSubview:UZLabel([NSString stringWithFormat:@"%.0f", s.speedKmh],
                                    [UZFontToken metricNumber:46 weight:UIFontWeightBold],
                                    [UZColorToken textPrimary])];
    [mid addArrangedSubview:UZLabel(@"km/h", [UZFontToken caption:12], [UZColorToken textTertiary])];
    [mid addArrangedSubview:Spacer()];
    [col addArrangedSubview:mid];

    // 第三行：三枚等宽胶囊，不会被挤成省略号
    UIStackView *chips = UZHStack(6);
    chips.distribution = UIStackViewDistributionFillEqually;
    BOOL brakeUp = NN(d[@"electronichandbrakeStatus"]) != 0;
    BOOL engineOn = On(d[@"engineStatus"]);
    [chips addArrangedSubview:UZStatusChip([NSString stringWithFormat:@"档位 %@", UZGear(s.gear)], YES, nil)];
    [chips addArrangedSubview:UZStatusChip(brakeUp ? @"手刹 已夹紧" : @"手刹 已释放", brakeUp,
                                           [UZColorToken warn])];
    [chips addArrangedSubview:UZStatusChip(engineOn ? @"发动机 运转" : @"发动机 熄火", NO, nil)];
    [col addArrangedSubview:chips];

    NSInteger age = [self minutesSince:s.lastUpdatedAt];
    if (age >= 10) {
        [col addArrangedSubview:UZNote([NSString stringWithFormat:
            @"数据为 %ld 分钟前上报；车辆熄火休眠期间不会刷新，锁车/门窗状态可能已变化。", (long)age])];
    }

    UZPin(col, card, UZSpacing4);
    [self.stack addArrangedSubview:card];
}

#pragma mark - 车身（纯胶囊，不用示意图）

/// 一枚状态条目：左标题、右状态
- (UIView *)pill:(NSString *)title state:(NSString *)state on:(BOOL)on {
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    UIColor *tint = on ? [UZColorToken warn] : [UZColorToken textSecondary];
    box.backgroundColor = on ? [[UZColorToken warn] colorWithAlphaComponent:0.12] : [UZColorToken fillMuted];
    box.layer.cornerRadius = 12;
    UILabel *l = UZLabel(title, [UZFontToken caption:12], [UZColorToken textSecondary]);
    UILabel *r = UZLabel(state, [UZFontToken body:12 weight:UIFontWeightSemibold], tint);
    r.textAlignment = NSTextAlignmentRight;
    [r setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [box addSubview:l];
    [box addSubview:r];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:10],
        [l.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
        [r.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-10],
        [r.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
        [r.leadingAnchor constraintGreaterThanOrEqualToAnchor:l.trailingAnchor constant:6],
        [box.heightAnchor constraintEqualToConstant:38]]];
    return box;
}

- (void)buildBody:(NSDictionary *)d {
    UIView *card = UZCard();
    UIStackView *col = UZVStack(UZSpacing3);
    [col addArrangedSubview:UZCardTitle(@"车身")];

    BOOL lf = On(d[@"leftFrontDoor"]), rf = On(d[@"rightFrontDoor"]);
    BOOL lr = On(d[@"leftRearDoor"]), rr = On(d[@"rightRearDoor"]);
    BOOL trunk = On(d[@"trunk"]), hood = On(d[@"hood"]), roof = On(d[@"sunroof"]);
    BOOL locked = On(d[@"driverDoorLock"]);
    double wLF = NN(d[@"leftAnteriorWindowDegree"]), wRF = NN(d[@"rightAnteriorWindowDegree"]);
    double wLR = NN(d[@"leftRearWindowDegree"]), wRR = NN(d[@"rightRearWindowDegree"]);
    double maxWin = MAX(MAX(wLF, wRF), MAX(wLR, wRR));

    // 锁车总状态：整宽一条。数据过期时不说死，避免"明明锁了却显示未锁"
    NSInteger age = [self minutesSince:self.status.lastUpdatedAt];
    BOOL stale = age >= 10;
    UIView *lockBox = [UIView new];
    lockBox.translatesAutoresizingMaskIntoConstraints = NO;
    UIColor *lockColor = locked ? [UZColorToken ok] : (stale ? [UZColorToken textSecondary] : [UZColorToken warn]);
    lockBox.backgroundColor = [lockColor colorWithAlphaComponent:0.10];
    lockBox.layer.cornerRadius = 12;
    NSString *lockTitle = locked ? @"已锁车" : (stale ? @"未锁车？" : @"未锁车");
    UILabel *lt = UZLabel(lockTitle, [UZFontToken body:14 weight:UIFontWeightSemibold], lockColor);
    NSString *lockHint = locked ? @"四门已上锁"
        : (stale ? [NSString stringWithFormat:@"%ld 分钟前上报，可能已变化", (long)age] : @"车门可被拉开");
    UILabel *lh = UZLabel(lockHint, [UZFontToken caption:11], [UZColorToken textTertiary]);
    lh.textAlignment = NSTextAlignmentRight;
    [lockBox addSubview:lt];
    [lockBox addSubview:lh];
    [NSLayoutConstraint activateConstraints:@[
        [lt.leadingAnchor constraintEqualToAnchor:lockBox.leadingAnchor constant:12],
        [lt.topAnchor constraintEqualToAnchor:lockBox.topAnchor constant:10],
        [lt.bottomAnchor constraintEqualToAnchor:lockBox.bottomAnchor constant:-10],
        [lh.trailingAnchor constraintEqualToAnchor:lockBox.trailingAnchor constant:-12],
        [lh.centerYAnchor constraintEqualToAnchor:lockBox.centerYAnchor]]];
    [col addArrangedSubview:lockBox];

    NSArray *items = @[@[@"左前门", @(lf)], @[@"右前门", @(rf)],
                       @[@"左后门", @(lr)], @[@"右后门", @(rr)],
                       @[@"后备厢", @(trunk)], @[@"引擎盖", @(hood)],
                       @[@"天窗", @(roof)], @[@"车窗", @(maxWin > 0)]];
    for (NSInteger i = 0; i < items.count; i += 2) {
        UIStackView *row = UZHStack(UZSpacing2);
        row.distribution = UIStackViewDistributionFillEqually;
        for (NSInteger j = i; j < MIN(i + 2, (NSInteger)items.count); j++) {
            NSArray *it = items[j];
            BOOL on = [it[1] boolValue];
            NSString *state = on ? @"开" : @"关";
            if ([it[0] isEqualToString:@"车窗"] && maxWin > 0) {
                state = [NSString stringWithFormat:@"%.0f%%", maxWin];
            }
            [row addArrangedSubview:[self pill:it[0] state:state on:on]];
        }
        [col addArrangedSubview:row];
    }

    UZPin(col, card, UZSpacing4);
    [self.stack addArrangedSubview:card];
}

#pragma mark - 空调与温度

- (void)buildClimate:(NSDictionary *)d {
    UIView *card = UZCard();
    UIStackView *col = UZVStack(UZSpacing3);
    [col addArrangedSubview:UZCardTitle(@"座舱温度")];

    UIStackView *grid = UZHStack(UZSpacing3);
    grid.distribution = UIStackViewDistributionFillEqually;
    [grid addArrangedSubview:UZMetricTile(@"车内", UZTemp(d[@"vehicleTemperature"]), @"°C", nil)];
    [grid addArrangedSubview:UZMetricTile(@"车外", UZTemp(d[@"environmentalTemp"]), @"°C", nil)];
    NSString *ac = UZTemp(d[@"airConditioningSetTemperature"]);
    [grid addArrangedSubview:UZMetricTile(@"空调设定", [ac isEqualToString:@"—"] ? @"关" : ac,
                                        [ac isEqualToString:@"—"] ? @"" : @"°C",
                                        [ac isEqualToString:@"—"] ? [UZColorToken textTertiary] : nil)];
    [col addArrangedSubview:grid];

    BOOL airOn = NN(d[@"airStatus"]) != 0 || NN(d[@"airSystemStatus"]) != 0;
    UIStackView *row = UZHStack(6);
    [row addArrangedSubview:UZStatusChip(airOn ? @"空调 开" : @"空调 关", airOn, nil)];
    [row addArrangedSubview:UZStatusChip(NN(d[@"airRecycleStatus"]) != 0 ? @"内循环" : @"外循环", NO, nil)];
    [row addArrangedSubview:UZStatusChip(NN(d[@"airPurifierStatus"]) != 0 ? @"净化 开" : @"净化 关",
                                         NN(d[@"airPurifierStatus"]) != 0, nil)];
    [row addArrangedSubview:Spacer()];
    [col addArrangedSubview:row];

    UZPin(col, card, UZSpacing4);
    [self.stack addArrangedSubview:card];
}

#pragma mark - 灯光

- (void)buildLights:(NSDictionary *)d {
    UIView *card = UZCard();
    UIStackView *col = UZVStack(UZSpacing3);
    [col addArrangedSubview:UZCardTitle(@"灯光")];

    NSArray *items = @[@[@"近光", @(On(d[@"lowBeam"]))],
                       @[@"远光", @(On(d[@"highBeam"]))],
                       @[@"示廓", @(On(d[@"positionLamp"]))],
                       @[@"前雾", @(On(d[@"frontFoglamp"]))],
                       @[@"后雾", @(On(d[@"rearFoglamp"]))],
                       @[@"双闪", @(On(d[@"dangerousLightStatus"]) || On(d[@"dangerousLight"]))]];
    for (NSInteger r = 0; r < 2; r++) {
        UIStackView *row = UZHStack(6);
        row.distribution = UIStackViewDistributionFillEqually;
        for (NSInteger c = 0; c < 3; c++) {
            NSArray *it = items[r * 3 + c];
            BOOL on = [it[1] boolValue];
            [row addArrangedSubview:UZStatusChip(it[0], on, [UZColorToken warn])];
        }
        [col addArrangedSubview:row];
    }

    UZPin(col, card, UZSpacing4);
    [self.stack addArrangedSubview:card];
}

#pragma mark - 轮胎

- (void)buildTires:(UZVehicleStatus *)s data:(NSDictionary *)d {
    UIView *card = UZCard();
    UIStackView *col = UZVStack(UZSpacing3);
    [col addArrangedSubview:UZCardTitle(@"胎压 · 原始返回值")];

    NSDictionary *t = [CCEstimator tires:d];
    NSDictionary *w = t[@"wheels"];
    NSArray *keys = @[@"lf", @"rf", @"lr", @"rr"];
    NSDictionary *tempKey = @{@"lf": @"leftFrontTireTemperature", @"rf": @"rightFrontTireTemperature",
                              @"lr": @"leftRearTireTemperature", @"rr": @"rightRearTireTemperature"};
    NSDictionary *warnKey = @{@"lf": @"lfPressureWarning", @"rf": @"rfPressureWarning",
                              @"lr": @"lrPressureWarning", @"rr": @"rrPressureWarning"};
    for (NSInteger r = 0; r < 2; r++) {
        UIStackView *row = UZHStack(UZSpacing3);
        row.distribution = UIStackViewDistributionFillEqually;
        for (NSInteger c = 0; c < 2; c++) {
            NSString *k = keys[r * 2 + c];
            NSDictionary *wh = w[k];
            double cold = [wh[@"cold"] doubleValue];
            BOOL bad = cold > 0 && (cold < 210 || cold > 290);
            BOOL warn = On(d[warnKey[k]]);
            NSString *title = wh[@"name"] ?: k;
            id rawTemp = d[tempKey[k]];
            NSString *tTemp = [rawTemp isKindOfClass:NSNumber.class]
                ? [NSString stringWithFormat:@"%.0f", [rawTemp doubleValue]] : @"—";
            if (![tTemp isEqualToString:@"—"]) title = [NSString stringWithFormat:@"%@ · %@°C", title, tTemp];
            [row addArrangedSubview:UZMetricTile(title,
                                                 cold > 0 ? [NSString stringWithFormat:@"%.0f", cold] : @"—",
                                                 @"kPa",
                                                 (bad || warn) ? [UZColorToken warn] : nil)];
        }
        [col addArrangedSubview:row];
    }

    NSString *verdict = t[@"verdict"];
    if (verdict.length) {
        [col addArrangedSubview:UZNote([NSString stringWithFormat:@"原始返回值 · %@", verdict])];
    }
    UZPin(col, card, UZSpacing4);
    [self.stack addArrangedSubview:card];
}

#pragma mark - 底部：里程 / 通信

- (void)buildFooter:(UZVehicleStatus *)s data:(NSDictionary *)d {
    UIView *card = UZCard();
    UIStackView *col = UZVStack(UZSpacing3);
    [col addArrangedSubview:UZCardTitle(@"里程与通信")];

    UIStackView *grid = UZHStack(UZSpacing3);
    grid.distribution = UIStackViewDistributionFillEqually;
    [grid addArrangedSubview:UZMetricTile(@"总里程", [NSString stringWithFormat:@"%ld", (long)s.odometerKm], @"km", nil)];
    [grid addArrangedSubview:UZMetricTile(@"距下次保养",
        s.serviceLeftKm > 0 ? [NSString stringWithFormat:@"%ld", (long)s.serviceLeftKm] : @"—",
        @"km", nil)];
    [grid addArrangedSubview:UZMetricTile(@"12V 电瓶",
        s.auxVoltage > 0 ? [NSString stringWithFormat:@"%.1f", s.auxVoltage] : @"—", @"V",
        (s.auxVoltage > 0 && s.auxVoltage < 11.8) ? [UZColorToken warn] : nil)];
    [col addArrangedSubview:grid];

    [col addArrangedSubview:UZMicroRow(@"卫星 / 信号",
        [NSString stringWithFormat:@"%ld 颗 / %ld dBm", (long)s.satelliteCount, (long)s.signalDbm])];
    [col addArrangedSubview:UZMicroRow(@"车机上报", s.telemetryAt ? [self clock:s.telemetryAt] : @"—")];
    [col addArrangedSubview:UZMicroRow(@"服务端刷新", s.lastUpdatedAt ? [self clock:s.lastUpdatedAt] : @"—")];
    [col addArrangedSubview:UZMicroRow(@"协议版本", UZDisplayString(d[@"protocolVer"]))];
    NSDictionary *loc = [UZStore shared].loc;
    NSString *addr = loc[@"address"] ?: loc[@"poiName"];
    if (addr.length) [col addArrangedSubview:UZMicroRow(@"位置", addr)];

    [col addArrangedSubview:UZNote(@"档位 / 手刹等枚举值未实车标定，带 ? 表示接口原始值；完整字段见「原始数据」。")];
    UZPin(col, card, UZSpacing4);
    [self.stack addArrangedSubview:card];
}

#pragma mark - 小工具

- (NSString *)clock:(NSDate *)date {
    static NSDateFormatter *f = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [NSDateFormatter new];
        f.dateFormat = @"MM-dd HH:mm";
        f.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    });
    return [f stringFromDate:date];
}

- (NSString *)stamp:(NSDate *)date {
    if (!date) return @"—";
    NSInteger m = [self minutesSince:date];
    if (m < 1) return @"刚刚上报";
    if (m < 60) return [NSString stringWithFormat:@"%ld 分钟前", (long)m];
    return [self clock:date];
}

- (NSInteger)minutesSince:(NSDate *)date {
    if (!date) return 0;
    return (NSInteger)MAX(0, -[date timeIntervalSinceNow] / 60.0);
}

@end
