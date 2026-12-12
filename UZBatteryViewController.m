#import "UZBatteryViewController.h"
#import "UZDesignTokens.h"
#import "UZRingProgressView.h"
#import "UZVoltageChartView.h"
#import "UZWidgets.h"
#import "UZProbeChartView.h"
#import "UZCellStripView.h"

@implementation UZBatteryViewController

- (instancetype)initWithNibName:(NSString *)name bundle:(NSBundle *)bundle {
    self = [super initWithNibName:name bundle:bundle];
    if (self) {
        self.title = @"电池";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"电池"
                                                        image:[UIImage systemImageNamed:@"battery.100"]
                                                selectedImage:[UIImage systemImageNamed:@"battery.100"]];
    }
    return self;
}

- (void)rebuild {
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];
    UZVehicleStatus *s = self.status;
    if (!s) {
        [self addEmptyCardWithText:@"还没有电池数据"];
        return;
    }
    [self buildRings:s];
    [self buildChart:s];
    [self buildCellStrip:s];
    [self buildProbes:s];
    [self buildStats:s];
    [self buildBasis:s];
}

- (void)buildRings:(UZVehicleStatus *)s {
    UIStackView *pair = UZHStack(UZSpacing3);
    pair.distribution = UIStackViewDistributionFillEqually;
    pair.alignment = UIStackViewAlignmentFill;

    NSArray *items = @[
        @[@"电池 SOH", @(s.soh), [UZColorToken brand]],
        @[@"一致性", @(s.cellInfo.consistencyScore), [UZColorToken accentViolet]],
    ];
    NSArray<UZRingProgressView *> *rings = @[[UZRingProgressView new], [UZRingProgressView new]];
    for (NSInteger i = 0; i < 2; i++) {
        UIView *card = UZCard();
        UIStackView *v = UZVStack(UZSpacing1);
        v.alignment = UIStackViewAlignmentCenter;
        [card addSubview:v];
        UZPin(v, card, UZSpacing4);

        UZRingProgressView *ring = rings[i];
        ring.translatesAutoresizingMaskIntoConstraints = NO;
        ring.progressColor = (UIColor *)items[i][2];
        UIView *wrap = [UIView new];
        wrap.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:ring];
        UILabel *num = UZLabel([NSString stringWithFormat:@"%@", items[i][1]],
                               [UZFontToken metricNumber:30 weight:UIFontWeightMedium],
                               [UZColorToken textPrimary]);
        num.textAlignment = NSTextAlignmentCenter;
        [wrap addSubview:num];
        [NSLayoutConstraint activateConstraints:@[
            [ring.topAnchor constraintEqualToAnchor:wrap.topAnchor],
            [ring.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
            [ring.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
            [ring.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
            [wrap.widthAnchor constraintEqualToConstant:104],
            [wrap.heightAnchor constraintEqualToConstant:104],
            [num.centerXAnchor constraintEqualToAnchor:ring.centerXAnchor],
            [num.centerYAnchor constraintEqualToAnchor:ring.centerYAnchor],
        ]];
        [v addArrangedSubview:wrap];
        [v addArrangedSubview:UZLabel(items[i][0], [UZFontToken caption:12], [UZColorToken textSecondary])];
        [pair addArrangedSubview:card];
    }
    [self.stack addArrangedSubview:pair];

    dispatch_async(dispatch_get_main_queue(), ^{
        [rings[0] setProgress:MAX(0, MIN(1, s.soh / 100.0)) animated:YES];
        [rings[1] setProgress:MAX(0, MIN(1, s.cellInfo.consistencyScore / 100.0)) animated:YES];
    });
}

- (void)buildChart:(UZVehicleStatus *)s {
    UIStackView *inner = nil;
    UIView *card = UZSectionCard(@"单体电压", &inner);
    NSArray<NSNumber *> *cells = s.cells;
    if (cells.count < 2) {
        [inner addArrangedSubview:UZNote(@"本次上报没有单体电压数组")];
        [self.stack addArrangedSubview:card];
        return;
    }

    UZVoltageChartView *chart = [UZVoltageChartView new];
    chart.translatesAutoresizingMaskIntoConstraints = NO;
    [chart.heightAnchor constraintEqualToConstant:180].active = YES;

    double mn = 99, mx = 0;
    NSInteger lowIdx = 0;
    for (NSInteger i = 0; i < (NSInteger)cells.count; i++) {
        double v = [cells[i] doubleValue];
        if (v < mn) { mn = v; lowIdx = i; }
        if (v > mx) mx = v;
    }
    UZVoltageChartConfig *cfg = [UZVoltageChartConfig new];
    cfg.voltages = cells;
    cfg.outlierIndex = lowIdx + 1;
    cfg.yMin = mn - 0.01;
    cfg.yMax = mx + 0.01;
    [chart configure:cfg];
    [inner addArrangedSubview:chart];
    [self registerAnimatable:chart];
    [inner addArrangedSubview:UZNote([NSString stringWithFormat:
        @"%ld 节 · 纵轴 %.2f–%.2f V · 紫点为最低节（第 %ld 节）",
        (long)cells.count, cfg.yMin, cfg.yMax, (long)(lowIdx + 1)])];
    [self.stack addArrangedSubview:card];
}

#pragma mark - 电压偏差条带

- (void)buildCellStrip:(UZVehicleStatus *)s {
    if (s.cells.count < 2) return;
    UIStackView *inner = nil;
    UIView *card = UZSectionCard(@"单体偏差分布", &inner);

    UZCellStripView *strip = [UZCellStripView new];
    strip.translatesAutoresizingMaskIntoConstraints = NO;
    [strip.heightAnchor constraintEqualToConstant:64].active = YES;
    [strip configureWithCells:s.cells];
    [inner addArrangedSubview:strip];
    [self registerAnimatable:strip];

    if (strip.worstIndex > 0) {
        [inner addArrangedSubview:UZKeyValueRow(@"偏差最大",
            [NSString stringWithFormat:@"第 %ld 节 · %+.0f mV", (long)strip.worstIndex, strip.worstMv],
            fabs(strip.worstMv) >= 15 ? [UZColorToken danger] : [UZColorToken warn])];
    }
    [inner addArrangedSubview:UZNote(@"每节一根柱，向上=高于均值；绿 <5 mV、橙 <15 mV、红 ≥15 mV。")];
    [self.stack addArrangedSubview:card];
}

#pragma mark - 温度探针

- (void)buildProbes:(UZVehicleStatus *)s {
    UIStackView *inner = nil;
    UIView *card = UZSectionCard(@"温度探针", &inner);
    if (!s.probes.count) {
        [inner addArrangedSubview:UZNote(@"本次上报没有 probeTemperatures 数组")];
        [self.stack addArrangedSubview:card];
        return;
    }
    UZProbeChartView *chart = [UZProbeChartView new];
    chart.translatesAutoresizingMaskIntoConstraints = NO;
    [chart.heightAnchor constraintEqualToConstant:140].active = YES;
    [chart configureWithProbes:s.probes declared:s.probeDeclared];
    [inner addArrangedSubview:chart];
    [self registerAnimatable:chart];

    NSString *note = chart.validCount < (NSInteger)s.probes.count
        ? [NSString stringWithFormat:@"%ld 个探针里 %ld 个有效，其余上报 215（未接入），画成空槽。",
           (long)s.probes.count, (long)chart.validCount]
        : [NSString stringWithFormat:@"%ld 个探针全部有效。", (long)s.probes.count];
    [inner addArrangedSubview:UZNote(note)];
    [inner addArrangedSubview:UZNote(@"绿=常温，橙=≥40℃，紫=≤0℃；纵轴按有效值范围自动放大。")];
    [self.stack addArrangedSubview:card];
}

- (void)buildStats:(UZVehicleStatus *)s {
    UIStackView *inner = nil;
    UIView *card = UZSectionCard(@"一致性判读", &inner);
    UZBatteryCellInfo *c = s.cellInfo;
    if (!c) {
        [inner addArrangedSubview:UZNote(@"缺少单体数据，无法判读")];
    } else {
        [inner addArrangedSubview:UZKeyValueRow(@"最高单体",
            [NSString stringWithFormat:@"%.3f V", c.maxVoltage], nil)];
        [inner addArrangedSubview:UZKeyValueRow(@"最低单体",
            [NSString stringWithFormat:@"%.3f V", c.minVoltage], nil)];
        [inner addArrangedSubview:UZKeyValueRow(@"压差",
            [NSString stringWithFormat:@"%.0f mV", c.packDeltaMv],
            c.packDeltaMv > 40 ? [UZColorToken warn] : [UZColorToken textPrimary])];
        [inner addArrangedSubview:UZKeyValueRow(@"标准差",
            [NSString stringWithFormat:@"%.1f mV", c.stdDevMv], nil)];
        [inner addArrangedSubview:UZKeyValueRow(@"单体数 / 总压",
            [NSString stringWithFormat:@"%ld 节 / %.1f V", (long)c.cellCount, c.packVoltage], nil)];
        [inner addArrangedSubview:UZKeyValueRow(@"电池温度", c.temperatureRange ?: @"—", nil)];
        if (c.outlierText.length)
            [inner addArrangedSubview:UZNote(c.outlierText)];
        [inner addArrangedSubview:UZNote(@"评分 = 压差 + 标准差 + 离群 + 电压平台四项加权，未测容量。")];
    }
    [self.stack addArrangedSubview:card];
}

- (void)buildBasis:(UZVehicleStatus *)s {
    UIStackView *inner = nil;
    UIView *card = UZSectionCard(@"SOH 估算口径", &inner);
    [inner addArrangedSubview:UZKeyValueRow(@"电压平台偏差",
        [NSString stringWithFormat:@"%.0f mV", s.sohPlatformMv], nil)];
    [inner addArrangedSubview:UZKeyValueRow(@"期望单体电压",
        [NSString stringWithFormat:@"%.3f V", s.sohExpectV], nil)];
    [inner addArrangedSubview:UZKeyValueRow(@"置信度", s.sohConfidence ?: @"—", nil)];
    if (s.sohBasis.length) [inner addArrangedSubview:UZNote(s.sohBasis)];
    [self.stack addArrangedSubview:card];
}

@end
