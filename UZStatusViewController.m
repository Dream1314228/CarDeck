#import "UZStatusViewController.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZStore.h"
#import "UZFieldMap.h"
#import "CCEstimator.h"
#import "DataVC.h"

static double N2(id v) { return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0; }
static BOOL On2(id v) { return N2(v) != 0; }

@implementation UZStatusViewController

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"状态"
                                                        image:[UIImage systemImageNamed:@"waveform.path.ecg"]
                                                selectedImage:[UIImage systemImageNamed:@"waveform.path.ecg"]];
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
    [self addHeader:self.pageTitle ?: @"状态" subtitle:nil];
    UZVehicleStatus *s = [UZStore shared].status;
    NSDictionary *d = [UZStore shared].data;
    if (!s) {
        UIView *card = UZGlass();
        UIStackView *col = [UIStackView new];
        col.axis = UILayoutConstraintAxisVertical;
        col.translatesAutoresizingMaskIntoConstraints = NO;
        [col addArrangedSubview:UZLabel(@"还没有车况数据", [UIFont systemFontOfSize:14],
                                        [UZColorToken textSecondary])];
        UZPin(col, card, 18);
        [self.stack addArrangedSubview:card];
        return;
    }
    [self tires:s data:d];
    [self body:d];
    [self lights:d];
    [self climate:s data:d];
    [self mileage:s];
    [self checks:d];
}

- (void)tires:(UZVehicleStatus *)s data:(NSDictionary *)d {
    [self addGroupTitle:@"轮胎压力" topGap:8];
    NSDictionary *t = [CCEstimator tires:d];
    NSDictionary *w = t[@"wheels"];
    NSArray *keys = @[@"lf", @"rf", @"lr", @"rr"];
    NSDictionary *tk = @{@"lf": @"leftFrontTireTemperature", @"rf": @"rightFrontTireTemperature",
                         @"lr": @"leftRearTireTemperature", @"rr": @"rightRearTireTemperature"};
    NSMutableArray *tiles = [NSMutableArray array];
    for (NSString *k in keys) {
        NSDictionary *wh = w[k];
        double cold = [wh[@"cold"] doubleValue];
        BOOL bad = cold > 0 && (cold < 210 || cold > 290);
        NSNumber *tp = [d[tk[k]] isKindOfClass:NSNumber.class] ? d[tk[k]] : nil;
        [tiles addObject:UZInfoTile(wh[@"name"] ?: k,
                                    cold > 0 ? [NSString stringWithFormat:@"%.0f", cold] : @"—",
                                    @"kPa",
                                    tp ? [NSString stringWithFormat:@"胎温 %.0f°C", tp.doubleValue] : @"胎温 —",
                                    bad ? [UZColorToken warn] : [UZColorToken brand], NO)];
    }
    [self.stack addArrangedSubview:[self rowOf:@[tiles[0], tiles[1]]]];
    [self.stack addArrangedSubview:[self rowOf:@[tiles[2], tiles[3]]]];
}

- (void)body:(NSDictionary *)d {
    [self addGroupTitle:@"车身与门窗" topGap:8];
    NSArray *items = @[@[@"左前门", @"leftFrontDoor"], @[@"右前门", @"rightFrontDoor"],
                       @[@"左后门", @"leftRearDoor"], @[@"右后门", @"rightRearDoor"],
                       @[@"后备厢", @"trunk"], @[@"引擎盖", @"hood"],
                       @[@"天窗", @"sunroof"],
                       @[@"车窗开度", [NSNull null]]];
    [self kvCard:items data:d];
}

- (void)lights:(NSDictionary *)d {
    [self addGroupTitle:@"灯光" topGap:8];
    NSArray *items = @[@[@"近光", @"lowBeam"], @[@"远光", @"highBeam"],
                       @[@"示廓灯", @"positionLamp"], @[@"前雾灯", @"frontFoglamp"],
                       @[@"后雾灯", @"rearFoglamp"], @[@"双闪", @"dangerousLightStatus"]];
    [self kvCard:items data:d];
}

- (void)climate:(UZVehicleStatus *)s data:(NSDictionary *)d {
    [self addGroupTitle:@"座舱" topGap:8];
    NSString *in = s.cabinTemp != 0 ? [NSString stringWithFormat:@"%.0f", s.cabinTemp] : @"—";
    NSString *out = s.outsideTemp != 0 ? [NSString stringWithFormat:@"%.0f", s.outsideTemp] : @"—";
    NSString *ac = s.acSetTemp > 0 ? [NSString stringWithFormat:@"%.0f", s.acSetTemp] : @"关";
    [self.stack addArrangedSubview:[self rowOf:@[
        UZInfoTile(@"车内", in, @"°C", nil, [UZColorToken warn], NO),
        UZInfoTile(@"车外", out, @"°C", nil, [UZColorToken brand], NO)]]];
    [self.stack addArrangedSubview:[self rowOf:@[
        UZInfoTile(@"空调设定", ac, [ac isEqualToString:@"关"] ? @"" : @"°C",
                   On2(d[@"airStatus"]) ? @"运行中" : @"已关闭", [UZColorToken ok], NO),
        UZInfoTile(@"空气质量", On2(d[@"airPurifierStatus"]) ? @"净化中" : @"—", @"",
                   nil, [UZColorToken accentViolet], NO)]]];
}

- (void)mileage:(UZVehicleStatus *)s {
    [self addGroupTitle:@"里程与电气" topGap:8];
    [self.stack addArrangedSubview:[self rowOf:@[
        UZInfoTile(@"总里程", [NSString stringWithFormat:@"%ld", (long)s.odometerKm], @"km",
                   nil, [UZColorToken brand], NO),
        UZInfoTile(@"距保养", s.serviceLeftKm > 0 ? [NSString stringWithFormat:@"%ld", (long)s.serviceLeftKm] : @"—", @"km",
                   s.serviceLeftDays > 0 ? [NSString stringWithFormat:@"约 %ld 天", (long)s.serviceLeftDays] : nil,
                   [UZColorToken textSecondary], NO)]]];
}

/// 一组「标签 —— 值」行，值走字段自定义映射
- (void)kvCard:(NSArray<NSArray *> *)items data:(NSDictionary *)d {
    UZFieldMap *fm = [UZFieldMap shared];
    UIView *card = UZGlass();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 10;
    col.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSArray *it in items) {
        NSString *label = it[0];
        id fv = it[1];
        NSString *field = (fv == [NSNull null]) ? nil : fv;
        NSString *text;
        if (!field) {
            double maxW = MAX(MAX(N2(d[@"leftAnteriorWindowDegree"]), N2(d[@"rightAnteriorWindowDegree"])),
                              MAX(N2(d[@"leftRearWindowDegree"]), N2(d[@"rightRearWindowDegree"])));
            text = maxW > 0 ? [NSString stringWithFormat:@"%.0f%%", maxW] : @"全关";
        } else {
            NSString *fallback = [label isEqualToString:@"双闪"]
                ? (On2(d[field]) ? @"开" : @"关")
                : (On2(d[field]) ? @"开" : @"关");
            text = [fm labelFor:field raw:d[field] fallback:fallback];
        }
        UIStackView *line = [UIStackView new];
        line.axis = UILayoutConstraintAxisHorizontal;
        line.spacing = 8;
        line.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *k = UZLabel(label, [UIFont systemFontOfSize:13.5], [UZColorToken textSecondary]);
        UILabel *v = UZLabel(text, [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold],
                             [text containsString:@"开"] ? [UZColorToken warn] : [UZColorToken textPrimary]);
        v.textAlignment = NSTextAlignmentRight;
        UIView *sp = [UIView new];
        [sp setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        [line addArrangedSubview:k];
        [line addArrangedSubview:sp];
        [line addArrangedSubview:v];
        [col addArrangedSubview:line];
    }
    [card.heightAnchor constraintEqualToConstant:items.count * 22 + 32].active = YES;
    UZPin(col, card, 16);
    [self.stack addArrangedSubview:card];
}

- (void)checks:(NSDictionary *)d {
    [self addGroupTitle:@"系统检查" topGap:8];
    UZFieldMap *fm = [UZFieldMap shared];

    NSArray *defs = @[@"电子手刹:electronichandbrakeStatus", @"充电枪:chargingGunConnectionState",
                      @"胎压监测:tyrePressureStatus"];
    UIView *card = UZGlass();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 0;
    col.translatesAutoresizingMaskIntoConstraints = NO;

    for (NSUInteger i = 0; i < defs.count; i++) {
        NSArray *parts = [defs[i] componentsSeparatedByString:@":"];
        NSString *label = parts[0], *field = parts[1];
        id raw = d[field];
        NSString *fallback;
        if ([field isEqualToString:@"electronichandbrakeStatus"]) {
            fallback = On2(raw) ? @"已夹紧" : @"已释放";
        } else if ([field isEqualToString:@"chargingGunConnectionState"]) {
            fallback = On2(raw) ? @"已连接" : @"未连接";
        } else if ([field isEqualToString:@"tyrePressureStatus"]) {
            fallback = [raw isKindOfClass:NSNumber.class]
                ? [NSString stringWithFormat:@"返回 %@%@", raw, [raw doubleValue] != 0 ? @" · 待核实" : @""]
                : @"状态未知";
        } else {
            fallback = On2(raw) ? @"开" : @"关";
        }
        NSString *text = [field isEqualToString:@"tyrePressureStatus"]
            ? fallback : [fm labelFor:field raw:raw fallback:fallback];
        BOOL warn = [text containsString:@"告警"] || [text containsString:@"未连接"]
                 || [text containsString:@"有门未关"];

        UIStackView *line = [UIStackView new];
        line.axis = UILayoutConstraintAxisHorizontal;
        line.spacing = 8;
        line.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *k = UZLabel(label, [UIFont systemFontOfSize:13.5], [UZColorToken textSecondary]);
        k.numberOfLines = 1;
        UILabel *v = UZLabel(text, [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold],
                             warn ? [UZColorToken warn] : [UZColorToken textPrimary]);
        v.textAlignment = NSTextAlignmentRight;
        v.numberOfLines = 1;
        UIView *sp = [UIView new];
        [sp setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        [line addArrangedSubview:k];
        [line addArrangedSubview:sp];
        [line addArrangedSubview:v];
        [col addArrangedSubview:line];
        [col setCustomSpacing:12 afterView:line];
        if (i + 1 < defs.count) {
            UIView *sep = [UIView new];
            sep.translatesAutoresizingMaskIntoConstraints = NO;
            sep.backgroundColor = [[UZColorToken separator] colorWithAlphaComponent:0.5];
            [sep.heightAnchor constraintEqualToConstant:0.5].active = YES;
            [col addArrangedSubview:sep];
            [col setCustomSpacing:12 afterView:sep];
        }
    }
    [card.heightAnchor constraintEqualToConstant:212].active = YES;
    UZPin(col, card, 16);
    [self.stack addArrangedSubview:card];

    UIButton *raw = [UIButton buttonWithType:UIButtonTypeSystem];
    [raw setTitle:@"查看原始数据（241 个字段）›" forState:UIControlStateNormal];
    raw.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [raw setTitleColor:[UZColorToken brand] forState:UIControlStateNormal];
    raw.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [raw addTarget:self action:@selector(openRaw) forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:raw];
}

- (void)openRaw { [self.navigationController pushViewController:[DataVC new] animated:YES]; }

@end
