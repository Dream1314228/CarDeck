#import "UZBatteryPage.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZStore.h"

static double NB(id v) { return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0; }

@implementation UZBatteryPage

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"电池"
                                                        image:[UIImage systemImageNamed:@"bolt.batteryblock"]
                                                selectedImage:[UIImage systemImageNamed:@"bolt.batteryblock.fill"]];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuild)
                                                 name:UZStoreDidUpdateNotification object:nil];
}

- (void)rebuild {
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];
    [self addHeader:@"电池" subtitle:nil];
    UZVehicleStatus *s = [UZStore shared].status;
    NSDictionary *d = [UZStore shared].data;
    if (!s) { return; }

    // 顶部：SOC + 续航
    [self.stack addArrangedSubview:[self rowOf:@[
        UZInfoTile(@"剩余电量", [NSString stringWithFormat:@"%ld", (long)s.soc], @"%",
                   s.chargingOn ? @"充电中" : nil, [UZColorToken ok], NO),
        UZInfoTile(@"纯电续航", [NSString stringWithFormat:@"%ld", (long)s.electricRangeKm], @"km",
                   [NSString stringWithFormat:@"总续航 %ld km", (long)s.totalRangeKm], [UZColorToken brand], NO)]]];

    [self addGroupTitle:@"电池健康" topGap:8];
    [self.stack addArrangedSubview:[self rowOf:@[
        UZInfoTile(@"健康度", s.soh > 0 ? [NSString stringWithFormat:@"%ld", (long)s.soh] : @"—", @"%",
                   s.sohConfidence, [UZColorToken brand], NO),
        UZInfoTile(@"单体压差", s.cellInfo ? [NSString stringWithFormat:@"%.0f", s.cellInfo.packDeltaMv] : @"—", @"mV",
                   s.cellInfo ? [NSString stringWithFormat:@"%ld 串", (long)s.cellInfo.cellCount] : nil,
                   [UZColorToken accentViolet], NO)]]];

    double maxV = NB(d[@"maxVoltageBattery"]);
    double minV = NB(d[@"minVoltageBattery"]);
    [self.stack addArrangedSubview:[self rowOf:@[
        UZInfoTile(@"最高单体", maxV > 0 ? [NSString stringWithFormat:@"%.3f", maxV] : @"—", @"V",
                   maxV > 0 ? [NSString stringWithFormat:@"第 %ld 号", (long)NB(d[@"maxVoltageBatteryNum"])] : nil,
                   [UZColorToken ok], NO),
        UZInfoTile(@"最低单体", minV > 0 ? [NSString stringWithFormat:@"%.3f", minV] : @"—", @"V",
                   minV > 0 ? [NSString stringWithFormat:@"第 %ld 号", (long)NB(d[@"minVoltageBatteryNum"])] : nil,
                   [UZColorToken warn], NO)]]];

    double tMax = NB(d[@"maxTemperatureValue"]), tMin = NB(d[@"minTemperatureValue"]);
    [self.stack addArrangedSubview:[self rowOf:@[
        UZInfoTile(@"最高温度", tMax > 0 ? [NSString stringWithFormat:@"%.0f", tMax] : @"—", @"°C",
                   d[@"maxTemperatureProbe"] ? [NSString stringWithFormat:@"探针 %@", d[@"maxTemperatureProbe"]] : nil,
                   [UZColorToken danger], NO),
        UZInfoTile(@"最低温度", tMin > 0 ? [NSString stringWithFormat:@"%.0f", tMin] : @"—", @"°C",
                   d[@"minTemperatureProbe"] ? [NSString stringWithFormat:@"探针 %@", d[@"minTemperatureProbe"]] : nil,
                   [UZColorToken ok], NO)]]];

    [self addGroupTitle:@"充电与电气" topGap:8];
    double packV = NB(d[@"totalVoltage"]);
    double maxV2 = NB(d[@"maxVoltageBattery"]), minV2 = NB(d[@"minVoltageBattery"]);
    [self.stack addArrangedSubview:[self rowOf:@[
        UZInfoTile(@"包电压", packV > 0 ? [NSString stringWithFormat:@"%.1f", packV] : @"—", @"V",
                   [NSString stringWithFormat:@"%ld 串", (long)NB(d[@"maxVoltageBatteryNum"])],
                   [UZColorToken brand], NO),
        UZInfoTile(@"单体均值", (maxV2 + minV2) > 0 ? [NSString stringWithFormat:@"%.3f", (maxV2 + minV2) / 2] : @"—", @"V",
                   nil, [UZColorToken textSecondary], NO)]]];

    NSString *gun = s.chargeGun;
    NSString *chargeState = s.chargingOn
        ? [NSString stringWithFormat:@"充电中 · %.1f kW · 枪 %@", s.chargePowerKw, gun ?: @"—"]
        : @"未充电";
    UIView *card = UZGlass();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 6;
    col.translatesAutoresizingMaskIntoConstraints = NO;
    [col addArrangedSubview:UZLabel(chargeState, [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold],
                                    s.chargingOn ? [UZColorToken ok] : [UZColorToken textSecondary])];
    if (s.chargeMinutes > 0) {
        [col addArrangedSubview:UZLabel([NSString stringWithFormat:@"预计剩余 %ld 分钟", (long)s.chargeMinutes],
                                        [UIFont systemFontOfSize:12], [UZColorToken textTertiary])];
    }
    [card.heightAnchor constraintEqualToConstant:70].active = YES;
    UZPin(col, card, 16);
    [self.stack addArrangedSubview:card];
}

@end
