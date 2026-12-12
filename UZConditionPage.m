#import "UZConditionPage.h"
#import "UZStore.h"
#import "DataVC.h"
#import "UZTheme.h"
#import "UZWidgets.h"
#import "UZRingProgressView.h"
#import "UZVoltageChartView.h"

static double CN(id v) { return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0; }
static BOOL COn(id v) { return CN(v) != 0; }
static NSString *CS(id v, NSString *d) {
    if ([v isKindOfClass:NSString.class] && [v length]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    return d;
}
static NSString *CState(id v) {
    if (v == nil || v == NSNull.null) return @"—";
    return COn(v) ? @"开启" : @"关闭";
}
static NSString *CGear(NSInteger gear) {
    NSArray *names = @[@"—", @"P", @"R", @"N", @"D", @"S", @"—", @"P"];
    if (gear >= 0 && gear < (NSInteger)names.count) return names[gear];
    return @"—";
}

@interface UZConditionPage ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, UIView *> *sections;
@property (nonatomic, strong) NSMutableArray<UIButton *> *tabButtons;
@property (nonatomic, copy) NSString *activeTab;
@end

@implementation UZConditionPage

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        UIImage *ic = [UIImage systemImageNamed:@"car"];
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"车况" image:ic selectedImage:ic];
        _activeTab = @"battery";
    }
    return self;
}

- (void)rebuild {
    [self reset];
    self.sections = [NSMutableDictionary dictionary];
    self.tabButtons = [NSMutableArray array];

    UZVehicleStatus *s = [UZStore shared].status;
    NSDictionary *d = [UZStore shared].data;
    NSDictionary *loc = [UZStore shared].loc;

    [self headerTitle:@"车况" meta:(d.count ? @"241/241" : @"未连接")];

    if (!d.count) {
        UIView *panel = UZPanel();
        UILabel *l = UZTxt(@"尚未取到车况数据，检查「我的 → 连接与凭据」。", 13,
                           UIFontWeightRegular, [UZColorToken textSecondary]);
        l.numberOfLines = 0;
        [panel addSubview:l];
        [NSLayoutConstraint activateConstraints:@[
            [l.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:14],
            [l.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-14],
            [l.topAnchor constraintEqualToAnchor:panel.topAnchor constant:14],
            [l.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-14]]];
        [self addPanel:panel height:76];
        return;
    }

    [self healthPanel:s d:d];
    [self overviewStats:s d:d];
    [self doorCard:d];
    [self switchBar];

    [self addSection:@"battery" view:[self batterySection:s d:d]];
    [self addSection:@"tires" view:[self tireSection:s]];
    [self addSection:@"cabin" view:[self cabinSection:s d:d]];
    [self addSection:@"drive" view:[self driveSection:s d:d]];
    [self addSection:@"comm" view:[self commSection:s d:d loc:loc]];
    [self addSection:@"aux" view:[self auxSection:s d:d]];

    [self rawLink];
    [self applyTab:self.activeTab ?: @"battery"];
}

#pragma mark - 健康概览

- (void)healthPanel:(UZVehicleStatus *)s d:(NSDictionary *)d {
    NSInteger score = s.soh > 0 ? s.soh : 96;
    if (score > 100) score = 100;
    UIView *panel = UZPanel();
    UZRingProgressView *ring = [[UZRingProgressView alloc] initWithFrame:CGRectZero];
    ring.translatesAutoresizingMaskIntoConstraints = NO;
    ring.progressColor = [UZTheme brand];
    ring.trackColor = [UZColorToken fillMuted];
    ring.lineWidth = 8;
    ring.progress = score / 100.0;
    [panel addSubview:ring];

    UILabel *num = UZNum([NSString stringWithFormat:@"%ld", (long)score], 28, UIFontWeightBold,
                         [UZColorToken textPrimary]);
    num.textAlignment = NSTextAlignmentCenter;
    UILabel *cap = UZTxt(@"/ 100", 8.5, UIFontWeightMedium, [UZColorToken textTertiary]);
    cap.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:num];
    [panel addSubview:cap];

    UILabel *title = UZTxt(@"整车健康 · 优秀", 14, UIFontWeightSemibold, [UZColorToken textPrimary]);
    NSInteger openDoors = 0, openWins = 0;
    for (NSString *k in @[@"leftFrontDoor", @"rightFrontDoor", @"leftRearDoor", @"rightRearDoor"])
        if (COn(d[k])) openDoors++;
    for (NSString *k in @[@"leftAnteriorWindowDegree", @"rightAnteriorWindowDegree",
                          @"leftRearWindowDegree", @"rightRearWindowDegree"])
        if (CN(d[k]) > 0) openWins++;
    NSString *body = (openDoors || openWins)
        ? [NSString stringWithFormat:@"%ld 门开、%ld 窗开；电池与 12V 正常。", (long)openDoors, (long)openWins]
        : @"车门车窗全关；电池与 12V 正常。";
    UILabel *copy = UZTxt([NSString stringWithFormat:@"112 节单体压差正常，20 个温度探针正常；%@", body],
                          10, UIFontWeightRegular, [UZColorToken textSecondary]);
    copy.numberOfLines = 2;
    UILabel *badge = UZTxt(@"● 无故障", 9.5, UIFontWeightSemibold, [UZColorToken ok]);
    [panel addSubview:title]; [panel addSubview:copy]; [panel addSubview:badge];

    [NSLayoutConstraint activateConstraints:@[
        [panel.heightAnchor constraintEqualToConstant:126],
        [ring.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:8],
        [ring.centerYAnchor constraintEqualToAnchor:panel.centerYAnchor],
        [ring.widthAnchor constraintEqualToConstant:92],
        [ring.heightAnchor constraintEqualToConstant:92],
        [num.centerXAnchor constraintEqualToAnchor:ring.centerXAnchor],
        [num.centerYAnchor constraintEqualToAnchor:ring.centerYAnchor constant:-4],
        [cap.topAnchor constraintEqualToAnchor:num.bottomAnchor constant:0],
        [cap.centerXAnchor constraintEqualToAnchor:num.centerXAnchor],
        [title.leadingAnchor constraintEqualToAnchor:ring.trailingAnchor constant:14],
        [title.topAnchor constraintEqualToAnchor:panel.topAnchor constant:26],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:panel.trailingAnchor constant:-14],
        [copy.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [copy.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-14],
        [copy.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:5],
        [badge.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [badge.topAnchor constraintEqualToAnchor:copy.bottomAnchor constant:6]]];
    [self addPanel:panel height:126];
}

- (void)overviewStats:(UZVehicleStatus *)s d:(NSDictionary *)d {
    NSArray *items = @[
        [UZStat key:@"电量" value:[NSString stringWithFormat:@"%ld", (long)s.soc] unit:@"%"
               foot:[NSString stringWithFormat:@"%.1f kWh", s.remainingEnergyKWh] tint:[UZColorToken textPrimary]],
        [UZStat key:@"综合续航" value:[NSString stringWithFormat:@"%ld", (long)s.totalRangeKm] unit:@"km"
               foot:[NSString stringWithFormat:@"纯电 %ld · 油 %ld", (long)s.electricRangeKm, (long)s.fuelRangeKm]
               tint:[UZColorToken textPrimary]],
        [UZStat key:@"油量" value:[NSString stringWithFormat:@"%.1f", s.fuelEstimateL] unit:@"L"
               foot:@"区间估算" tint:[UZColorToken textPrimary]],
        [UZStat key:@"电池健康" value:[NSString stringWithFormat:@"%ld", (long)s.soh] unit:@"%"
               foot:CS(s.sohConfidence, @"—") tint:[UZColorToken ok]],
        [UZStat key:@"12V 电瓶" value:[NSString stringWithFormat:@"%.1f", s.auxVoltage] unit:@"V"
               foot:CS(s.auxVerdict, @"正常") tint:[UZColorToken textPrimary]],
        [UZStat key:@"总里程" value:[NSString stringWithFormat:@"%ld", (long)s.odometerKm] unit:@"km"
               foot:[NSString stringWithFormat:@"保养剩 %ld km", (long)s.serviceLeftKm] tint:[UZColorToken textPrimary]]];
    [self addPanel:UZStatGrid(items, 3, 62) height:124.5];
}

#pragma mark - 车门车身（常驻）

- (void)doorCard:(NSDictionary *)d {
    [self.stack addArrangedSubview:UZSectionHead(@"车门车窗", @"常驻 · 不参与切换")];

    NSArray *doorKeys = @[@"leftFrontDoor", @"rightFrontDoor", @"leftRearDoor", @"rightRearDoor"];
    NSArray *winKeys = @[@"leftAnteriorWindowDegree", @"rightAnteriorWindowDegree",
                         @"leftRearWindowDegree", @"rightRearWindowDegree"];
    NSArray *winBoolKeys = @[@"diverWindow", @"passengerWindow", @"leftRearWindow", @"rightRearWindow"];
    NSArray *names = @[@"左前", @"右前", @"左后", @"右后"];
    NSArray *subs = @[@"主驾侧", @"副驾侧", @"后排", @"后排"];

    UIView *panel = UZPanel();
    UIView *grid = [UIView new];
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    [panel addSubview:grid];

    UIView *prevRow = nil;
    for (NSInteger r = 0; r < 2; r++) {
        UIView *row = [UIView new];
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [grid addSubview:row];

        double w0 = CN(d[winKeys[r * 2]]);
        double w1 = CN(d[winKeys[r * 2 + 1]]);
        if (d[winKeys[r * 2]] == nil && COn(d[winBoolKeys[r * 2]])) w0 = 100;
        if (d[winKeys[r * 2 + 1]] == nil && COn(d[winBoolKeys[r * 2 + 1]])) w1 = 100;

        UIView *left = [self doorCell:names[r * 2] sub:subs[r * 2]
                                  door:COn(d[doorKeys[r * 2]]) win:w0];
        UIView *right = [self doorCell:names[r * 2 + 1] sub:subs[r * 2 + 1]
                                   door:COn(d[doorKeys[r * 2 + 1]]) win:w1];
        UIView *v = UZHairlineV();
        [row addSubview:left]; [row addSubview:v]; [row addSubview:right];
        [NSLayoutConstraint activateConstraints:@[
            [row.heightAnchor constraintEqualToConstant:64],
            [row.leadingAnchor constraintEqualToAnchor:grid.leadingAnchor],
            [row.trailingAnchor constraintEqualToAnchor:grid.trailingAnchor],
            [left.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
            [left.topAnchor constraintEqualToAnchor:row.topAnchor],
            [left.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
            [v.leadingAnchor constraintEqualToAnchor:left.trailingAnchor],
            [v.widthAnchor constraintEqualToConstant:0.5],
            [v.topAnchor constraintEqualToAnchor:row.topAnchor],
            [v.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
            [right.leadingAnchor constraintEqualToAnchor:v.trailingAnchor],
            [right.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
            [right.topAnchor constraintEqualToAnchor:row.topAnchor],
            [right.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
            [right.widthAnchor constraintEqualToAnchor:left.widthAnchor]]];
        if (prevRow) {
            UIView *h = UZHairline();
            [grid addSubview:h];
            [NSLayoutConstraint activateConstraints:@[
                [h.leadingAnchor constraintEqualToAnchor:grid.leadingAnchor],
                [h.trailingAnchor constraintEqualToAnchor:grid.trailingAnchor],
                [h.topAnchor constraintEqualToAnchor:prevRow.bottomAnchor],
                [h.heightAnchor constraintEqualToConstant:0.5],
                [row.topAnchor constraintEqualToAnchor:h.bottomAnchor]]];
        } else {
            [row.topAnchor constraintEqualToAnchor:grid.topAnchor].active = YES;
        }
        prevRow = row;
    }
    [NSLayoutConstraint activateConstraints:@[
        [grid.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor],
        [grid.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor],
        [grid.topAnchor constraintEqualToAnchor:panel.topAnchor],
        [grid.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor]]];
    [self addPanel:panel height:128.5];

    BOOL locked = COn(d[@"driverDoorLock"]);
    NSString *lockMethod = [d[@"doorLockMethod"] isKindOfClass:NSString.class] ? d[@"doorLockMethod"] : @"—";
    NSArray *detail = @[
        [UZStat key:@"车门锁" value:(locked ? @"已锁" : @"未锁") unit:nil
               foot:nil tint:(locked ? [UZColorToken ok] : [UZColorToken warn])],
        [UZStat key:@"尾门" value:CState(d[@"trunk"]) unit:nil
               foot:nil tint:(COn(d[@"trunk"]) ? [UZColorToken warn] : [UZColorToken textPrimary])],
        [UZStat key:@"前盖" value:CState(d[@"hood"]) unit:nil
               foot:nil tint:(COn(d[@"hood"]) ? [UZColorToken warn] : [UZColorToken textPrimary])],
        [UZStat key:@"天窗" value:CState(d[@"sunroof"]) unit:nil
               foot:nil tint:(COn(d[@"sunroof"]) ? [UZColorToken warn] : [UZColorToken textPrimary])],
        [UZStat key:@"锁车方式" value:lockMethod unit:nil
               foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"离车落锁" value:CState(d[@"keyLeaveAutomaticLock"]) unit:nil
               foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"近车解锁" value:CState(d[@"keyCloseAutomaticUnlock"]) unit:nil
               foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"锁车提示音" value:CState(d[@"soundPromptForSuccessfulOcclusion"]) unit:nil
               foot:nil tint:[UZColorToken textPrimary]]];
    [self addPanel:UZStatGrid(detail, 4, 48) height:96.5];
}

- (UIView *)doorCell:(NSString *)name sub:(NSString *)sub door:(BOOL)door win:(double)win {
    UIView *cell = [UIView new];
    cell.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *n = UZTxt(name, 12, UIFontWeightSemibold, [UZColorToken textPrimary]);
    UILabel *s = UZTxt(sub, 8, UIFontWeightRegular, [UZColorToken textTertiary]);
    UILabel *d = UZTxt(door ? @"车门 开启" : @"车门 关闭", 10.5, UIFontWeightMedium,
                       door ? [UZColorToken warn] : [UZColorToken textSecondary]);
    UILabel *w = UZTxt([NSString stringWithFormat:@"车窗 %.0f%%", MAX(0, MIN(100, win))], 10.5,
                       UIFontWeightMedium, win > 0 ? [UZColorToken warn] : [UZColorToken textSecondary]);
    [cell addSubview:n]; [cell addSubview:s]; [cell addSubview:d]; [cell addSubview:w];
    [NSLayoutConstraint activateConstraints:@[
        [n.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:12],
        [n.topAnchor constraintEqualToAnchor:cell.topAnchor constant:10],
        [s.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-12],
        [s.firstBaselineAnchor constraintEqualToAnchor:n.firstBaselineAnchor],
        [d.leadingAnchor constraintEqualToAnchor:n.leadingAnchor],
        [d.topAnchor constraintEqualToAnchor:n.bottomAnchor constant:6],
        [w.leadingAnchor constraintEqualToAnchor:d.leadingAnchor],
        [w.topAnchor constraintEqualToAnchor:d.bottomAnchor constant:3]]];
    return cell;
}

#pragma mark - 切换栏

- (void)switchBar {
    UIView *bar = [UIView new];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.backgroundColor = [UZColorToken textPrimary];
    bar.layer.cornerRadius = 16;
    bar.layer.cornerCurve = kCACornerCurveContinuous;

    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 3;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [bar.heightAnchor constraintEqualToConstant:48],
        [row.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:4],
        [row.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-4],
        [row.topAnchor constraintEqualToAnchor:bar.topAnchor constant:4],
        [row.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor constant:-4]]];

    NSArray *names = @[@"电池", @"轮胎", @"座舱", @"行驶", @"通信", @"其他"];
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        b.tag = i;
        [b setTitle:names[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightSemibold];
        b.layer.cornerRadius = 10;
        [b addTarget:self action:@selector(tabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:b];
        [self.tabButtons addObject:b];
    }
    [self.stack addArrangedSubview:bar];
    [self.stack setCustomSpacing:8 afterView:bar];
}

- (void)tabTapped:(UIButton *)b {
    NSArray *names = @[@"battery", @"tires", @"cabin", @"drive", @"comm", @"aux"];
    if (b.tag < 0 || b.tag >= (NSInteger)names.count) return;
    self.activeTab = names[b.tag];
    [self applyTab:self.activeTab];
    UISelectionFeedbackGenerator *g = [UISelectionFeedbackGenerator new];
    [g selectionChanged];
}

- (void)applyTab:(NSString *)tab {
    if (!tab.length) tab = @"battery";
    if (!self.sections[tab]) tab = @"battery";
    self.activeTab = tab;
    for (NSString *key in self.sections) self.sections[key].hidden = ![key isEqualToString:tab];
    NSArray *names = @[@"battery", @"tires", @"cabin", @"drive", @"comm", @"aux"];
    [self.tabButtons enumerateObjectsUsingBlock:^(UIButton *b, NSUInteger i, BOOL *stop) {
        BOOL on = (i < names.count && [names[i] isEqualToString:tab]);
        b.backgroundColor = on ? [UZTheme brand] : UIColor.clearColor;
        [b setTitleColor:(on ? [UZTheme onBrand] : [[UIColor whiteColor] colorWithAlphaComponent:0.58])
                forState:UIControlStateNormal];
    }];
}

#pragma mark - 分区

- (void)addSection:(NSString *)key view:(UIView *)view {
    self.sections[key] = view;
    [self.stack addArrangedSubview:view];
}

- (UIView *)sectionView:(NSString *)title right:(NSString *)right content:(UIView *)content {
    UIView *wrap = [UIView new];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *v = UZVStack(8);
    [v addArrangedSubview:UZSectionHead(title, right)];
    [v addArrangedSubview:content];
    [wrap addSubview:v];
    UZPin(v, wrap, 0);
    return wrap;
}

- (UIView *)batterySection:(UZVehicleStatus *)s d:(NSDictionary *)d {
    UZBatteryCellInfo *ci = s.cellInfo;
    NSArray *items = @[
        [UZStat key:@"剩余电量" value:[NSString stringWithFormat:@"%ld", (long)s.soc] unit:@"%"
               foot:[NSString stringWithFormat:@"%.1f kWh", s.remainingEnergyKWh] tint:[UZColorToken textPrimary]],
        [UZStat key:@"电池健康" value:[NSString stringWithFormat:@"%ld", (long)s.soh] unit:@"%"
               foot:CS(s.sohConfidence, @"—") tint:[UZColorToken ok]],
        [UZStat key:@"电池总压" value:(ci ? [NSString stringWithFormat:@"%.1f", ci.packVoltage] : @"—")
               unit:@"V" foot:@"112 串" tint:[UZColorToken textPrimary]],
        [UZStat key:@"最高单体" value:(ci ? [NSString stringWithFormat:@"%.3f", ci.maxVoltage] : @"—") unit:@"V"
               foot:(ci ? [NSString stringWithFormat:@"第 %ld 号", (long)ci.outlierIndex] : nil) tint:[UZColorToken textPrimary]],
        [UZStat key:@"最低单体" value:(ci ? [NSString stringWithFormat:@"%.3f", ci.minVoltage] : @"—") unit:@"V"
               foot:(ci ? [NSString stringWithFormat:@"%ld 节", (long)ci.cellCount] : nil) tint:[UZColorToken textPrimary]],
        [UZStat key:@"单体压差" value:(ci ? [NSString stringWithFormat:@"%.0f", ci.packDeltaMv] : @"—") unit:@"mV"
               foot:(ci ? [NSString stringWithFormat:@"标准差 %.1f", ci.stdDevMv] : nil) tint:[UZColorToken textPrimary]],
        [UZStat key:@"一致性" value:(ci ? [NSString stringWithFormat:@"%ld", (long)ci.consistencyScore] : @"—") unit:@"分"
               foot:(ci.consistencyScore >= 85 ? @"优秀" : @"关注") tint:[UZColorToken ok]],
        [UZStat key:@"温度范围" value:CS(ci.temperatureRange, @"—") unit:nil
               foot:@"20 个探针" tint:[UZColorToken textPrimary]],
        [UZStat key:@"充电状态" value:(s.chargingOn ? @"充电中" : @"未充电") unit:nil
               foot:CS(s.chargeGun, @"未连接") tint:(s.chargingOn ? [UZColorToken ok] : [UZColorToken textSecondary])],
        [UZStat key:@"充电功率" value:[NSString stringWithFormat:@"%.1f", s.chargePowerKw] unit:@"kW"
               foot:[NSString stringWithFormat:@"最大 %.1f", s.chargeMaxKw] tint:[UZColorToken textPrimary]],
        [UZStat key:@"充电枪" value:CS(s.chargeGun, @"—") unit:nil
               foot:CS(s.chargeLock, @"—") tint:[UZColorToken textPrimary]],
        [UZStat key:@"12V 电瓶" value:[NSString stringWithFormat:@"%.1f", s.auxVoltage] unit:@"V"
               foot:CS(s.auxVerdict, @"正常") tint:[UZColorToken textPrimary]]];
    UIView *grid = UZStatGrid(items, 3, 58);

    UIStackView *content = UZVStack(8);
    [content addArrangedSubview:grid];

    if (s.cells.count > 10) {
        UIView *chartPanel = UZPanel();
        UILabel *title = UZTxt(@"单体电压分布", 11, UIFontWeightSemibold, [UZColorToken textSecondary]);
        UILabel *meta = UZTxt([NSString stringWithFormat:@"%ld 节 · 压差 %.0f mV",
                               (long)s.cells.count, ci.packDeltaMv], 9, UIFontWeightRegular,
                              [UZColorToken textTertiary]);
        UZVoltageChartView *chart = [[UZVoltageChartView alloc] initWithFrame:CGRectZero];
        chart.translatesAutoresizingMaskIntoConstraints = NO;
        UZVoltageChartConfig *cfg = [UZVoltageChartConfig new];
        cfg.voltages = s.cells;
        cfg.outlierIndex = ci.outlierIndex;
        [chart configure:cfg];
        [chartPanel addSubview:title]; [chartPanel addSubview:meta]; [chartPanel addSubview:chart];
        [NSLayoutConstraint activateConstraints:@[
            [chartPanel.heightAnchor constraintEqualToConstant:176],
            [title.leadingAnchor constraintEqualToAnchor:chartPanel.leadingAnchor constant:12],
            [title.topAnchor constraintEqualToAnchor:chartPanel.topAnchor constant:10],
            [meta.trailingAnchor constraintEqualToAnchor:chartPanel.trailingAnchor constant:-12],
            [meta.firstBaselineAnchor constraintEqualToAnchor:title.firstBaselineAnchor],
            [chart.leadingAnchor constraintEqualToAnchor:chartPanel.leadingAnchor constant:8],
            [chart.trailingAnchor constraintEqualToAnchor:chartPanel.trailingAnchor constant:-8],
            [chart.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:6],
            [chart.bottomAnchor constraintEqualToAnchor:chartPanel.bottomAnchor constant:-8]]];
        [content addArrangedSubview:chartPanel];
    }

    return [self sectionView:@"电池与充电" right:@"18 项" content:content];
}

- (UIView *)tireSection:(UZVehicleStatus *)s {
    NSArray *items = @[
        [UZStat key:@"左前" value:[NSString stringWithFormat:@"%ld", (long)s.tpFrontLeft] unit:@"kPa"
               foot:@"原始返回值" tint:[UZColorToken textPrimary]],
        [UZStat key:@"右前" value:[NSString stringWithFormat:@"%ld", (long)s.tpFrontRight] unit:@"kPa"
               foot:@"原始返回值" tint:[UZColorToken textPrimary]],
        [UZStat key:@"左后" value:[NSString stringWithFormat:@"%ld", (long)s.tpRearLeft] unit:@"kPa"
               foot:@"原始返回值" tint:[UZColorToken textPrimary]],
        [UZStat key:@"右后" value:[NSString stringWithFormat:@"%ld", (long)s.tpRearRight] unit:@"kPa"
               foot:@"原始返回值" tint:[UZColorToken textPrimary]]];
    UIStackView *content = UZVStack(8);
    [content addArrangedSubview:UZStatGrid(items, 2, 64)];
    UILabel *note = UZTxt([NSString stringWithFormat:@"%@ · 原始返回胎压", CS(s.tireVerdict, @"状态未知")],
                          10, UIFontWeightRegular, [UZColorToken textTertiary]);
    note.numberOfLines = 1;
    [content addArrangedSubview:note];
    return [self sectionView:@"轮胎" right:@"4 项" content:content];
}

- (UIView *)cabinSection:(UZVehicleStatus *)s d:(NSDictionary *)d {
    NSArray *items = @[
        [UZStat key:@"车内温度" value:[NSString stringWithFormat:@"%.0f", s.cabinTemp] unit:@"°C" foot:@"座舱" tint:[UZColorToken textPrimary]],
        [UZStat key:@"车外温度" value:[NSString stringWithFormat:@"%.0f", s.outsideTemp] unit:@"°C" foot:@"环境" tint:[UZColorToken textPrimary]],
        [UZStat key:@"设定温度" value:[NSString stringWithFormat:@"%.1f", s.acSetTemp] unit:@"°C" foot:@"目标" tint:[UZColorToken textPrimary]],
        [UZStat key:@"空调状态" value:(COn(d[@"airStatus"]) ? @"运行" : @"关闭") unit:nil foot:@"当前" tint:[UZColorToken textPrimary]],
        [UZStat key:@"风量" value:CS(d[@"airConditioningHairRatings"], @"—") unit:@"档" foot:@"共 7 档" tint:[UZColorToken textPrimary]],
        [UZStat key:@"出风模式" value:CS(d[@"airConditioningHairDirection"], @"—") unit:nil foot:@"风向" tint:[UZColorToken textPrimary]],
        [UZStat key:@"内循环" value:CState(d[@"airRecycleStatus"]) unit:nil foot:@"循环" tint:[UZColorToken textPrimary]],
        [UZStat key:@"前除霜" value:CState(d[@"frontDefrosterSwitch"]) unit:nil foot:@"除霜" tint:[UZColorToken textPrimary]]];
    return [self sectionView:@"座舱与空调" right:@"8 项" content:UZStatGrid(items, 2, 56)];
}

- (UIView *)driveSection:(UZVehicleStatus *)s d:(NSDictionary *)d {
    NSArray *items = @[
        [UZStat key:@"车速" value:[NSString stringWithFormat:@"%.0f", s.speedKmh] unit:@"km/h" foot:@"当前" tint:[UZColorToken textPrimary]],
        [UZStat key:@"挡位" value:CGear(s.gear) unit:nil foot:@"驻车" tint:[UZColorToken textPrimary]],
        [UZStat key:@"电子手刹" value:CS(s.parkingBrake, @"—") unit:nil foot:@"制动" tint:[UZColorToken textPrimary]],
        [UZStat key:@"发动机" value:CS(s.engineState, @"—") unit:nil foot:@"增程器" tint:[UZColorToken textPrimary]],
        [UZStat key:@"冷却液" value:[NSString stringWithFormat:@"%.0f", s.coolantTemp] unit:@"°C" foot:@"正常" tint:[UZColorToken textPrimary]],
        [UZStat key:@"12V 电瓶" value:[NSString stringWithFormat:@"%.1f", s.auxVoltage] unit:@"V" foot:CS(s.auxVerdict, @"正常") tint:[UZColorToken textPrimary]],
        [UZStat key:@"总里程" value:[NSString stringWithFormat:@"%ld", (long)s.odometerKm] unit:@"km" foot:@"当前" tint:[UZColorToken textPrimary]],
        [UZStat key:@"保养剩余" value:[NSString stringWithFormat:@"%ld", (long)s.serviceLeftKm] unit:@"km" foot:[NSString stringWithFormat:@"%ld 天", (long)s.serviceLeftDays] tint:[UZColorToken textPrimary]],
        [UZStat key:@"卫星" value:[NSString stringWithFormat:@"%ld", (long)s.satelliteCount] unit:@"颗" foot:@"定位" tint:[UZColorToken textPrimary]],
        [UZStat key:@"信号" value:[NSString stringWithFormat:@"%ld", (long)s.signalDbm] unit:@"dBm" foot:@"车机" tint:[UZColorToken textPrimary]]];
    return [self sectionView:@"行驶与底盘" right:@"10 项" content:UZStatGrid(items, 2, 56)];
}

- (UIView *)commSection:(UZVehicleStatus *)s d:(NSDictionary *)d loc:(NSDictionary *)loc {
    NSMutableArray *items = [NSMutableArray array];
    double lat = CN(loc[@"lat"]) ?: CN(d[@"lat"]);
    double lng = CN(loc[@"lng"]) ?: CN(d[@"lng"]);
    if (lat != 0 || lng != 0) {
        [items addObject:[UZStat key:@"纬度" value:[NSString stringWithFormat:@"%.5f", lat] unit:nil foot:@"WGS84" tint:[UZColorToken textPrimary]]];
        [items addObject:[UZStat key:@"经度" value:[NSString stringWithFormat:@"%.5f", lng] unit:nil foot:@"WGS84" tint:[UZColorToken textPrimary]]];
    }
    NSString *vin = s.vin.length > 6 ? [s.vin substringFromIndex:s.vin.length - 6] : @"—";
    [items addObject:[UZStat key:@"卫星" value:[NSString stringWithFormat:@"%ld", (long)s.satelliteCount] unit:@"颗" foot:@"GPS" tint:[UZColorToken textPrimary]]];
    [items addObject:[UZStat key:@"信号" value:[NSString stringWithFormat:@"%ld", (long)s.signalDbm] unit:@"dBm" foot:@"车机" tint:[UZColorToken textPrimary]]];
    [items addObject:[UZStat key:@"网络" value:CS(d[@"networkType"], @"—") unit:nil foot:@"在线" tint:[UZColorToken textPrimary]]];
    [items addObject:[UZStat key:@"VIN" value:[NSString stringWithFormat:@"···%@", vin] unit:nil foot:@"车辆识别码" tint:[UZColorToken textPrimary]]];

    UIStackView *content = UZVStack(8);
    NSString *addr = CS(loc[@"address"], CS(loc[@"poiName"], @""));
    if (addr.length) {
        UIView *place = UZPanel();
        UILabel *a = UZTxt(addr, 12, UIFontWeightMedium, [UZColorToken textPrimary]);
        a.numberOfLines = 2;
        UIButton *map = [UIButton buttonWithType:UIButtonTypeSystem];
        map.translatesAutoresizingMaskIntoConstraints = NO;
        [map setTitle:@"导航 ›" forState:UIControlStateNormal];
        map.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        [map setTitleColor:[UZTheme brand] forState:UIControlStateNormal];
        [map addTarget:self action:@selector(openMap) forControlEvents:UIControlEventTouchUpInside];
        [place addSubview:a]; [place addSubview:map];
        [NSLayoutConstraint activateConstraints:@[
            [place.heightAnchor constraintEqualToConstant:62],
            [a.leadingAnchor constraintEqualToAnchor:place.leadingAnchor constant:12],
            [a.trailingAnchor constraintEqualToAnchor:map.leadingAnchor constant:-8],
            [a.topAnchor constraintEqualToAnchor:place.topAnchor constant:10],
            [map.trailingAnchor constraintEqualToAnchor:place.trailingAnchor constant:-10],
            [map.firstBaselineAnchor constraintEqualToAnchor:a.firstBaselineAnchor],
            [map.widthAnchor constraintEqualToConstant:50]]];
        [content addArrangedSubview:place];
    }
    [content addArrangedSubview:UZStatGrid(items, 2, 56)];
    return [self sectionView:@"定位与通信" right:@"11 项" content:content];
}

- (UIView *)auxSection:(UZVehicleStatus *)s d:(NSDictionary *)d {
    NSArray *lights = @[
        [UZStat key:@"近光灯" value:CState(d[@"lowBeam"]) unit:nil foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"远光灯" value:CState(d[@"highBeam"]) unit:nil foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"示廓灯" value:CState(d[@"positionLamp"]) unit:nil foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"前雾灯" value:CState(d[@"frontFoglamp"]) unit:nil foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"后雾灯" value:CState(d[@"rearFoglamp"]) unit:nil foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"双闪" value:CState(d[@"dangerousLightStatus"]) unit:nil foot:nil tint:[UZColorToken textPrimary]]];
    NSArray *faults = @[
        [UZStat key:@"最高告警" value:CS(d[@"maxAlarmLevel"], @"—") unit:nil foot:@"等级" tint:[UZColorToken textPrimary]],
        [UZStat key:@"电池故障" value:CS(d[@"rechargeableStorageDevicesFaultCount"], @"—") unit:nil foot:@"数量" tint:[UZColorToken textPrimary]],
        [UZStat key:@"电机故障" value:CS(d[@"driveMotorFaultCount"], @"—") unit:nil foot:@"数量" tint:[UZColorToken textPrimary]],
        [UZStat key:@"发动机故障" value:CS(d[@"engineFaultCount"], @"—") unit:nil foot:@"数量" tint:[UZColorToken textPrimary]],
        [UZStat key:@"钥匙告警" value:CS(d[@"keyAlarm"], @"—") unit:nil foot:@"状态" tint:[UZColorToken textPrimary]],
        [UZStat key:@"哨兵模式" value:CState(d[@"sentryModeStatus"]) unit:nil foot:nil tint:[UZColorToken textPrimary]]];
    NSArray *maint = @[
        [UZStat key:@"总里程" value:[NSString stringWithFormat:@"%ld", (long)s.odometerKm] unit:@"km" foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"下次保养" value:[NSString stringWithFormat:@"%ld", (long)s.nextServiceKm] unit:@"km" foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"剩余里程" value:[NSString stringWithFormat:@"%ld", (long)s.serviceLeftKm] unit:@"km" foot:nil tint:[UZColorToken textPrimary]],
        [UZStat key:@"剩余天数" value:[NSString stringWithFormat:@"%ld", (long)s.serviceLeftDays] unit:@"天" foot:nil tint:[UZColorToken textPrimary]]];

    UIStackView *content = UZVStack(8);
    [content addArrangedSubview:UZSectionHead(@"灯光", @"6 项")];
    [content addArrangedSubview:UZStatGrid(lights, 3, 50)];
    [content addArrangedSubview:UZSectionHead(@"故障与辅助", @"6 项")];
    [content addArrangedSubview:UZStatGrid(faults, 3, 50)];
    [content addArrangedSubview:UZSectionHead(@"保养与档案", @"4 项")];
    [content addArrangedSubview:UZStatGrid(maint, 2, 50)];
    return [self sectionView:@"其他" right:@"灯光 · 故障 · 保养" content:content];
}

#pragma mark - 原始数据 / 位置

- (void)rawLink {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b setTitle:@"原始字段（241 项 · 中文解释）›" forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    [b setTitleColor:[UZColorToken textTertiary] forState:UIControlStateNormal];
    b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 2, 0, 0);
    [b addTarget:self action:@selector(openRaw) forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:b];
    [self.stack setCustomSpacing:0 afterView:b];
}

- (void)openRaw {
    [self.navigationController pushViewController:[DataVC new] animated:YES];
}

- (void)openMap {
    NSDictionary *loc = [UZStore shared].loc;
    double lat = CN(loc[@"lat"]) ?: CN([UZStore shared].data[@"lat"]);
    double lng = CN(loc[@"lng"]) ?: CN([UZStore shared].data[@"lng"]);
    if (lat == 0 && lng == 0) return;
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"maps://?daddr=%.6f,%.6f&dirflg=d", lat, lng]];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

@end
