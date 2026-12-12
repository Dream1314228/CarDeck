#import "UZEnergyPage.h"
#import "UZStore.h"
#import "UZTheme.h"
#import "UZRingProgressView.h"
#import "UZCellStripView.h"
#import "CCEstimator.h"

static double EN(id v) { return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0; }
static BOOL EOn(id v) { return EN(v) != 0; }
static NSString *ES(id v, NSString *d) {
    if ([v isKindOfClass:NSString.class] && [v length]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    return d;
}

@interface UZEnergyPage ()
@property (nonatomic, assign) NSInteger segment;   // 0 电池 1 能耗
@end

@implementation UZEnergyPage

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        UIImage *ic = [UIImage systemImageNamed:@"bolt.fill"];
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"能耗" image:ic selectedImage:ic];
        _segment = 0;
    }
    return self;
}

- (void)rebuild {
    [self reset];
    UZVehicleStatus *s = [UZStore shared].status;
    NSDictionary *d = [UZStore shared].data;
    [self headerTitle:@"能耗与电池" meta:(s ? [NSString stringWithFormat:@"SOH %ld%%", (long)s.soh] : @"无数据")];
    [self segmented];
    if (!s || !d.count) {
        UIView *panel = UZPanel();
        UILabel *l = UZTxt(@"尚未取到车况数据。", 13, UIFontWeightRegular, [UZColorToken textSecondary]);
        [panel addSubview:l];
        [NSLayoutConstraint activateConstraints:@[
            [l.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:14],
            [l.topAnchor constraintEqualToAnchor:panel.topAnchor constant:14],
            [l.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-14]]];
        [self.stack addArrangedSubview:panel];
        return;
    }
    if (self.segment == 0) [self batteryTab:s d:d];
    else [self energyTab:s d:d];
}

#pragma mark - 分段

- (void)segmented {
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = [UZColorToken fillMuted];
    box.layer.cornerRadius = 9;

    NSMutableArray *btns = [NSMutableArray array];
    NSArray *names = @[@"电池", @"能耗"];
    for (NSInteger i = 0; i < 2; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        b.tag = i;
        [b setTitle:names[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        BOOL sel = (i == self.segment);
        [b setTitleColor:(sel ? [UZColorToken textPrimary] : [UZColorToken textTertiary]) forState:UIControlStateNormal];
        b.backgroundColor = sel ? [UZColorToken surface] : UIColor.clearColor;
        b.layer.cornerRadius = 7;
        [b addTarget:self action:@selector(segTapped:) forControlEvents:UIControlEventTouchUpInside];
        [box addSubview:b];
        [btns addObject:b];
    }
    // 两段等宽
    UIView *b0 = btns[0], *b1 = btns[1];
    [NSLayoutConstraint activateConstraints:@[
        [box.heightAnchor constraintEqualToConstant:32],
        [b0.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:3],
        [b0.topAnchor constraintEqualToAnchor:box.topAnchor constant:3],
        [b0.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-3],
        [b1.leadingAnchor constraintEqualToAnchor:b0.trailingAnchor constant:3],
        [b1.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-3],
        [b1.topAnchor constraintEqualToAnchor:box.topAnchor constant:3],
        [b1.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-3],
        [b1.widthAnchor constraintEqualToAnchor:b0.widthAnchor]]];
    [self.stack addArrangedSubview:box];
    [self.stack setCustomSpacing:0 afterView:box];
}

- (void)segTapped:(UIButton *)b {
    if (b.tag == self.segment) return;
    self.segment = b.tag;
    UISelectionFeedbackGenerator *g = [UISelectionFeedbackGenerator new];
    [g selectionChanged];
    [self rebuild];
}

#pragma mark - 电池

- (void)batteryTab:(UZVehicleStatus *)s d:(NSDictionary *)d {
    // 续航与健康：环 + 四行
    UIView *panel = UZPanel();
    UIView *left = [UIView new];
    left.translatesAutoresizingMaskIntoConstraints = NO;
    UZRingProgressView *ring = [[UZRingProgressView alloc] initWithFrame:CGRectZero];
    ring.translatesAutoresizingMaskIntoConstraints = NO;
    ring.progressColor = [UZTheme brand];
    ring.trackColor = [UZColorToken fillMuted];
    ring.lineWidth = 8;
    ring.progress = s.soh > 0 ? s.soh / 100.0 : 0;
    [left addSubview:ring];
    UILabel *big = UZNum(s.soh > 0 ? [NSString stringWithFormat:@"%ld", (long)s.soh] : @"--",
                         26, UIFontWeightBold, [UZColorToken textPrimary]);
    big.textAlignment = NSTextAlignmentCenter;
    UILabel *cap = UZTxt(@"健康度 %", 9.5, UIFontWeightSemibold, [UZColorToken textTertiary]);
    cap.textAlignment = NSTextAlignmentCenter;
    [left addSubview:big];
    [left addSubview:cap];
    [NSLayoutConstraint activateConstraints:@[
        [ring.centerXAnchor constraintEqualToAnchor:left.centerXAnchor],
        [ring.centerYAnchor constraintEqualToAnchor:left.centerYAnchor],
        [ring.widthAnchor constraintEqualToConstant:96],
        [ring.heightAnchor constraintEqualToConstant:96],
        [big.centerXAnchor constraintEqualToAnchor:left.centerXAnchor],
        [big.centerYAnchor constraintEqualToAnchor:left.centerYAnchor constant:-4],
        [cap.topAnchor constraintEqualToAnchor:big.bottomAnchor],
        [cap.centerXAnchor constraintEqualToAnchor:left.centerXAnchor]]];

    UIView *div = UZHairlineV();
    NSArray *rows = @[
        @[@"剩余电量", [NSString stringWithFormat:@"%ld%% · %.1f kWh", (long)s.soc, s.remainingEnergyKWh]],
        @[@"纯电续航", [NSString stringWithFormat:@"%ld km", (long)s.electricRangeKm]],
        @[@"燃油续航", [NSString stringWithFormat:@"%ld km", (long)s.fuelRangeKm]],
        @[@"SOH 置信", ES(s.sohConfidence, @"—")]];
    UIView *list = [self miniRows:rows rowH:26];
    [panel addSubview:left];
    [panel addSubview:div];
    [panel addSubview:list];
    [NSLayoutConstraint activateConstraints:@[
        [left.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:2],
        [left.topAnchor constraintEqualToAnchor:panel.topAnchor],
        [left.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor],
        [left.widthAnchor constraintEqualToConstant:112],
        [div.leadingAnchor constraintEqualToAnchor:left.trailingAnchor],
        [div.topAnchor constraintEqualToAnchor:panel.topAnchor constant:14],
        [div.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-14],
        [list.leadingAnchor constraintEqualToAnchor:div.trailingAnchor constant:14],
        [list.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-14],
        [list.centerYAnchor constraintEqualToAnchor:panel.centerYAnchor]]];
    [self addPanel:panel height:132];

    // 单体一致性
    UZBatteryCellInfo *ci = s.cellInfo;
    NSString *verdict = ci ? (ci.consistencyScore >= 85 ? @"良好" : (ci.consistencyScore >= 70 ? @"一般" : @"偏差"))
                           : @"—";
    [self.stack addArrangedSubview:UZSectionHead(@"单体一致性",
        [NSString stringWithFormat:@"%@ · %ld 串", verdict, (long)(ci.cellCount ?: 0)])];

    UIView *pack = UZPanel();
    NSArray *stats = @[
        [UZStat key:@"压差" value:(ci ? [NSString stringWithFormat:@"%.0f", ci.packDeltaMv] : @"—") unit:@"mV"
               foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"标准差" value:(ci ? [NSString stringWithFormat:@"%.1f", ci.stdDevMv] : @"—") unit:@"mV"
               foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"一致性" value:(ci ? [NSString stringWithFormat:@"%ld", (long)ci.consistencyScore] : @"—") unit:@"分"
               foot:ci.outlierText tint:[UZColorToken textPrimary]]];
    UIView *statRow = [self statRow:stats cellH:56];
    UIView *hair = UZHairline();

    UZCellStripView *strip = [UZCellStripView new];
    strip.translatesAutoresizingMaskIntoConstraints = NO;
    if (s.cells.count) [strip configureWithCells:s.cells];

    [pack addSubview:statRow];
    [pack addSubview:hair];
    [pack addSubview:strip];
    [NSLayoutConstraint activateConstraints:@[
        [statRow.leadingAnchor constraintEqualToAnchor:pack.leadingAnchor],
        [statRow.trailingAnchor constraintEqualToAnchor:pack.trailingAnchor],
        [statRow.topAnchor constraintEqualToAnchor:pack.topAnchor],
        [statRow.heightAnchor constraintEqualToConstant:56],
        [hair.leadingAnchor constraintEqualToAnchor:pack.leadingAnchor constant:12],
        [hair.trailingAnchor constraintEqualToAnchor:pack.trailingAnchor constant:-12],
        [hair.topAnchor constraintEqualToAnchor:statRow.bottomAnchor],
        [hair.heightAnchor constraintEqualToConstant:0.5],
        [strip.leadingAnchor constraintEqualToAnchor:pack.leadingAnchor constant:12],
        [strip.trailingAnchor constraintEqualToAnchor:pack.trailingAnchor constant:-12],
        [strip.topAnchor constraintEqualToAnchor:hair.bottomAnchor constant:6],
        [strip.bottomAnchor constraintEqualToAnchor:pack.bottomAnchor constant:-8]]];
    [self addPanel:pack height:112];

    // 温度与电压
    [self.stack addArrangedSubview:UZSectionHead(@"温度与电压", ci ? ci.temperatureRange : nil)];
    double tMax = EN(d[@"maxTemperatureValue"]), tMin = EN(d[@"minTemperatureValue"]);
    double vMax = EN(d[@"maxVoltageBattery"]), vMin = EN(d[@"minVoltageBattery"]);
    NSArray *tv = @[
        [UZStat key:@"最高温度" value:(tMax > 0 ? [NSString stringWithFormat:@"%.0f", tMax] : @"—") unit:@"°C"
               foot:(d[@"maxTemperatureProbe"] ? [NSString stringWithFormat:@"探针 %@", d[@"maxTemperatureProbe"]] : nil)
               tint:[UZColorToken textPrimary]],
        [UZStat key:@"最低温度" value:(tMin > 0 ? [NSString stringWithFormat:@"%.0f", tMin] : @"—") unit:@"°C"
               foot:(d[@"minTemperatureProbe"] ? [NSString stringWithFormat:@"探针 %@", d[@"minTemperatureProbe"]] : nil)
               tint:[UZColorToken textPrimary]],
        [UZStat key:@"包电压" value:(EN(d[@"totalVoltage"]) > 0 ? [NSString stringWithFormat:@"%.1f", EN(d[@"totalVoltage"])] : @"—")
               unit:@"V" foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"最高单体" value:(vMax > 0 ? [NSString stringWithFormat:@"%.3f", vMax] : @"—") unit:@"V"
               foot:(vMax > 0 ? [NSString stringWithFormat:@"第 %ld 号", (long)EN(d[@"maxVoltageBatteryNum"])] : nil)
               tint:[UZColorToken textPrimary]],
        [UZStat key:@"最低单体" value:(vMin > 0 ? [NSString stringWithFormat:@"%.3f", vMin] : @"—") unit:@"V"
               foot:(vMin > 0 ? [NSString stringWithFormat:@"第 %ld 号", (long)EN(d[@"minVoltageBatteryNum"])] : nil)
               tint:[UZColorToken textPrimary]],
        [UZStat key:@"12V 电瓶" value:(s.auxVoltage > 0 ? [NSString stringWithFormat:@"%.1f", s.auxVoltage] : @"—") unit:@"V"
               foot:ES(s.auxVerdict, nil) tint:[UZColorToken textPrimary]]];
    [self addPanel:UZStatGrid(tv, 3, 62) height:62 * 2 + 0.5];

    // 充电
    if (s.chargeGun.length || s.chargingOn) {
        [self.stack addArrangedSubview:UZSectionHead(@"充电",
            s.chargingOn ? [NSString stringWithFormat:@"%.1f kW", s.chargePowerKw] : @"未充电")];
        NSMutableArray *rows = [NSMutableArray array];
        [rows addObject:@[@"充电枪", ES(s.chargeGun, @"—"),
                          s.chargingOn ? [UZColorToken ok] : [UZColorToken textPrimary]]];
        if (s.chargingOn) {
            [rows addObject:@[@"功率 / 电压 / 电流",
                              [NSString stringWithFormat:@"%.1f kW · %.0fV · %.0fA",
                               s.chargePowerKw, s.chargeVolt, s.chargeAmp]]];
            if (s.chargeMinutes > 0)
                [rows addObject:@[@"预计剩余", [NSString stringWithFormat:@"%ld 分钟", (long)s.chargeMinutes]]];
        }
        [rows addObject:@[@"充电口锁", ES(s.chargeLock, @"—")]];
        [self addPanel:UZRowTable(rows, 34) height:34 * rows.count + (rows.count - 1) * 0.5];
    }
}

#pragma mark - 能耗

- (void)energyTab:(UZVehicleStatus *)s d:(NSDictionary *)d {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    double oilPrice = [ud doubleForKey:@"cc_oil_price"];
    double powerPrice = [ud doubleForKey:@"cc_power_price"];
    if (oilPrice <= 0) oilPrice = 7.35;
    if (powerPrice <= 0) powerPrice = 0.52;

    // 车机没有直接给电耗；表显剩余续航会波动，改用 CLTC 标称参考值（18.4 kWh / 125 km）。
    double kwh100 = 18.4 / 125.0 * 100.0;
    NSArray *items = @[
        [UZStat key:@"百公里油耗" value:(s.consumptionPer100 > 0 ? [NSString stringWithFormat:@"%.1f", s.consumptionPer100] : @"—")
               unit:@"L" foot:@"按剩余油量与油续航反推" tint:[UZColorToken textPrimary]],
        [UZStat key:@"百公里电耗" value:(kwh100 > 0 ? [NSString stringWithFormat:@"%.1f", kwh100] : @"—")
               unit:@"kWh" foot:@"CLTC 参考 · 18.4 kWh / 125 km" tint:[UZColorToken textPrimary]]];
    [self addPanel:UZStatGrid(items, 2, 72) height:72];

    // 续航分配
    [self.stack addArrangedSubview:UZSectionHead(@"续航分配",
        [NSString stringWithFormat:@"合计 %ld km", (long)s.totalRangeKm])];
    UIView *panel = UZPanel();
    UIView *bar = UZSplitBar(@[@(MAX(0, s.electricRangeKm)), @(MAX(0, s.fuelRangeKm))],
                             @[[UZTheme brand], [UZColorToken warn]], 8);
    UIView *lgE = [self legendDot:[UZTheme brand] text:[NSString stringWithFormat:@"电 %ld km", (long)s.electricRangeKm]];
    UIView *lgF = [self legendDot:[UZColorToken warn] text:[NSString stringWithFormat:@"油 %ld km", (long)s.fuelRangeKm]];
    UILabel *note = UZTxt([NSString stringWithFormat:@"油量估算 %.1f L（%.1f–%.1f L）",
                           s.fuelEstimateL, s.fuelLowL, s.fuelHighL],
                          10, UIFontWeightRegular, [UZColorToken textTertiary]);
    [panel addSubview:bar];
    [panel addSubview:lgE];
    [panel addSubview:lgF];
    [panel addSubview:note];
    [NSLayoutConstraint activateConstraints:@[
        [bar.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:14],
        [bar.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-14],
        [bar.topAnchor constraintEqualToAnchor:panel.topAnchor constant:14],
        [lgE.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [lgE.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:8],
        [lgF.leadingAnchor constraintEqualToAnchor:lgE.trailingAnchor constant:16],
        [lgF.topAnchor constraintEqualToAnchor:lgE.topAnchor],
        [note.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [note.topAnchor constraintEqualToAnchor:lgE.bottomAnchor constant:4]]];
    [self addPanel:panel height:76];

    // 成本
    NSDictionary *cost = [CCEstimator cost:d oilPrice:oilPrice powerPrice:powerPrice];
    if (cost) {
        [self.stack addArrangedSubview:UZSectionHead(@"用车成本",
            [NSString stringWithFormat:@"油价 %.2f · 电价 %.2f", oilPrice, powerPrice])];
        NSArray *rows = @[
            @[@"每公里（电）", [NSString stringWithFormat:@"%.2f 元", [cost[@"perKmPower"] doubleValue]]],
            @[@"每公里（油）", [NSString stringWithFormat:@"%.2f 元", [cost[@"perKmOil"] doubleValue]]],
            @[@"剩余能源价值", [NSString stringWithFormat:@"%.1f 元", [cost[@"remainCost"] doubleValue]]],
            @[@"按日均 40 km", [NSString stringWithFormat:@"%.1f 元 / 月", [cost[@"monthly"] doubleValue]]]];
        [self addPanel:UZRowTable(rows, 34) height:34 * 4 + 1.5];
    }

    // 里程与保养
    NSDictionary *m = [CCEstimator maintenance:d];
    double left = EN(m[@"left"]), cycle = EN(m[@"cycle"]);
    [self.stack addArrangedSubview:UZSectionHead(@"里程与保养",
        s.serviceLeftDays > 0 ? [NSString stringWithFormat:@"约 %ld 天后", (long)s.serviceLeftDays] : nil)];
    UIView *mile = UZPanel();
    NSArray *mileStats = @[
        [UZStat key:@"总里程" value:[NSString stringWithFormat:@"%ld", (long)s.odometerKm] unit:@"km"
               foot:(EN(m[@"next"]) > 0 ? [NSString stringWithFormat:@"下次 %ld km", (long)EN(m[@"next"])] : nil)
               tint:[UZColorToken textPrimary]],
        [UZStat key:@"距保养" value:(left > 0 ? [NSString stringWithFormat:@"%ld", (long)left] : @"—") unit:@"km"
               foot:(cycle > 0 ? [NSString stringWithFormat:@"周期 %.0f km", cycle] : nil)
               tint:[UZColorToken textPrimary]]];
    UIView *stats = UZStatGrid(mileStats, 2, 62);
    UIView *prog = UZSplitBar(@[@(MAX(0, cycle - left)), @(MAX(0, left))],
                              @[[UZTheme brand], [UZColorToken fillMuted]], 6);
    [mile addSubview:stats];
    [mile addSubview:prog];
    [NSLayoutConstraint activateConstraints:@[
        [stats.leadingAnchor constraintEqualToAnchor:mile.leadingAnchor],
        [stats.trailingAnchor constraintEqualToAnchor:mile.trailingAnchor],
        [stats.topAnchor constraintEqualToAnchor:mile.topAnchor],
        [prog.leadingAnchor constraintEqualToAnchor:mile.leadingAnchor constant:14],
        [prog.trailingAnchor constraintEqualToAnchor:mile.trailingAnchor constant:-14],
        [prog.topAnchor constraintEqualToAnchor:stats.bottomAnchor constant:8],
        [prog.bottomAnchor constraintEqualToAnchor:mile.bottomAnchor constant:-14]]];
    [self addPanel:mile height:90.5];
}

#pragma mark - 小件

- (UIView *)legendDot:(UIColor *)color text:(NSString *)text {
    UIView *v = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *dot = UZDot(color, 6);
    UILabel *l = UZTxt(text, 11, UIFontWeightMedium, [UZColorToken textSecondary]);
    [v addSubview:dot];
    [v addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [dot.leadingAnchor constraintEqualToAnchor:v.leadingAnchor],
        [dot.centerYAnchor constraintEqualToAnchor:v.centerYAnchor],
        [l.leadingAnchor constraintEqualToAnchor:dot.trailingAnchor constant:5],
        [l.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [l.topAnchor constraintEqualToAnchor:v.topAnchor],
        [l.bottomAnchor constraintEqualToAnchor:v.bottomAnchor]]];
    return v;
}

- (UIView *)miniRows:(NSArray<NSArray *> *)rows rowH:(CGFloat)rowH {
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:stack];
    for (NSUInteger i = 0; i < rows.count; i++) {
        UIView *line = [UIView new];
        line.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *k = UZTxt(rows[i][0], 11, UIFontWeightRegular, [UZColorToken textTertiary]);
        UILabel *v = UZNum(rows[i][1], 12, UIFontWeightSemibold, [UZColorToken textPrimary]);
        v.textAlignment = NSTextAlignmentRight;
        [line addSubview:k];
        [line addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [line.heightAnchor constraintEqualToConstant:rowH],
            [k.leadingAnchor constraintEqualToAnchor:line.leadingAnchor],
            [k.centerYAnchor constraintEqualToAnchor:line.centerYAnchor],
            [v.trailingAnchor constraintEqualToAnchor:line.trailingAnchor],
            [v.centerYAnchor constraintEqualToAnchor:line.centerYAnchor],
            [v.leadingAnchor constraintGreaterThanOrEqualToAnchor:k.trailingAnchor constant:6]]];
        [stack addArrangedSubview:line];
    }
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:box.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:box.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:box.bottomAnchor]]];
    return box;
}

/// 无外框的三格统计行（供包在此面板内）
- (UIView *)statRow:(NSArray<UZStat *> *)items cellH:(CGFloat)cellH {
    UIView *row = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *first = nil, *prev = nil;
    for (NSUInteger i = 0; i < items.count; i++) {
        if (i > 0) {
            UIView *h = UZHairlineV();
            [row addSubview:h];
            [h.topAnchor constraintEqualToAnchor:row.topAnchor].active = YES;
            [h.bottomAnchor constraintEqualToAnchor:row.bottomAnchor].active = YES;
            [h.widthAnchor constraintEqualToConstant:0.5].active = YES;
            [h.leadingAnchor constraintEqualToAnchor:prev.trailingAnchor].active = YES;
            prev = h;
        }
        UZStat *s = items[i];
        UIView *cell = [UIView new];
        cell.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *k = UZMicro(s.key);
        UIStackView *val = [UIStackView new];
        val.axis = UILayoutConstraintAxisHorizontal;
        val.alignment = UIStackViewAlignmentLastBaseline;
        val.spacing = 2;
        val.translatesAutoresizingMaskIntoConstraints = NO;
        [val addArrangedSubview:UZNum(s.value, 18, UIFontWeightSemibold, s.tint ?: [UZColorToken textPrimary])];
        if (s.unit.length) [val addArrangedSubview:UZTxt(s.unit, 9.5, UIFontWeightMedium, [UZColorToken textTertiary])];
        [cell addSubview:k];
        [cell addSubview:val];
        [NSLayoutConstraint activateConstraints:@[
            [k.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:12],
            [k.topAnchor constraintEqualToAnchor:cell.topAnchor constant:10],
            [val.leadingAnchor constraintEqualToAnchor:k.leadingAnchor],
            [val.topAnchor constraintEqualToAnchor:k.bottomAnchor constant:2]]];
        [row addSubview:cell];
        [cell.topAnchor constraintEqualToAnchor:row.topAnchor].active = YES;
        [cell.bottomAnchor constraintEqualToAnchor:row.bottomAnchor].active = YES;
        if (prev) [cell.leadingAnchor constraintEqualToAnchor:prev.trailingAnchor].active = YES;
        else [cell.leadingAnchor constraintEqualToAnchor:row.leadingAnchor].active = YES;
        if (!first) first = cell;
        else [cell.widthAnchor constraintEqualToAnchor:first.widthAnchor].active = YES;
        prev = cell;
    }
    if (prev) [prev.trailingAnchor constraintEqualToAnchor:row.trailingAnchor].active = YES;
    [row.heightAnchor constraintEqualToConstant:cellH].active = YES;
    return row;
}

@end
