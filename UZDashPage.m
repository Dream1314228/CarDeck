#import "UZDashPage.h"
#import "UZStore.h"
#import "UZTheme.h"
#import "UZRingProgressView.h"
#import "CCEstimator.h"
#import "CCControl.h"
#import "CCAPI.h"

static double UZN(id v) { return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0; }
static BOOL UZOn(id v) { return UZN(v) != 0; }
static NSString *UZS(id v, NSString *d) {
    if ([v isKindOfClass:NSString.class] && [v length]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    return d;
}

static NSString *s_modelVin(UZVehicleStatus *s);
static NSString *UZDashCmdName(NSString *c) {
    NSDictionary *m = @{@"LockDoor": @"锁车", @"UnLockDoor": @"解锁", @"OpenAir": @"开空调",
                        @"FlashLight": @"闪灯", @"OpenTrunk": @"开尾门"};
    return m[c] ?: c;
}

@interface UZDashPage ()
@property (nonatomic, strong) UILabel *statusLine;
@property (nonatomic, strong) UILabel *dot;
@end

@implementation UZDashPage

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        UIImage *ic = [UIImage systemImageNamed:@"square.grid.2x2"];
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"概览" image:ic selectedImage:ic];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
}

- (NSString *)freshText {
    NSInteger sec = [CCEstimator freshnessSeconds:[UZStore shared].data];
    if (sec < 0) return @"暂无数据";
    if (sec < 60) return @"刚刚更新";
    if (sec < 3600) return [NSString stringWithFormat:@"%ld 分钟前", (long)(sec / 60)];
    return [NSString stringWithFormat:@"%ld 小时前", (long)(sec / 3600)];
}

- (void)rebuild {
    [self reset];
    UZVehicleStatus *s = [UZStore shared].status;
    NSDictionary *d = [UZStore shared].data;
    BOOL online = [UZStore shared].online;

    [self brandHeader:s];
    [self statusStrip:online hasData:d.count > 0];
    [self tempBand:s];
    [self hero:s data:d];
    [self quickControl];
    [self bodyStatus:d];
    [self tires:d];
    [self mileage:s];
    [self footer:s];
}

#pragma mark - 状态条

- (void)statusStrip:(BOOL)online hasData:(BOOL)hasData {
    UZVehicleStatus *s = [UZStore shared].status;
    UIView *row = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row.heightAnchor constraintEqualToConstant:28].active = YES;

    self.dot = UZDot(online ? [UZColorToken ok] : [UZColorToken warn], 7);
    self.statusLine = UZTxt(hasData ? (online ? @"车机在线" : @"车机离线 · 展示缓存")
                                    : @"尚未取到车况",
                            12, UIFontWeightMedium, [UZColorToken textSecondary]);
    self.statusLine.numberOfLines = 1;

    UIButton *renew = [UIButton buttonWithType:UIButtonTypeSystem];
    renew.translatesAutoresizingMaskIntoConstraints = NO;
    [renew setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
    renew.tintColor = [UZTheme brand];
    renew.contentEdgeInsets = UIEdgeInsetsMake(4, 8, 4, 0);
    [renew addTarget:self action:@selector(refreshTapped) forControlEvents:UIControlEventTouchUpInside];

    UILabel *vin = UZTxt([s_modelVin(s) length] ? s_modelVin(s) : @"", 11, UIFontWeightRegular,
                         [UZColorToken textTertiary]);

    [row addSubview:self.dot];
    [row addSubview:self.statusLine];
    [row addSubview:vin];
    [row addSubview:renew];
    [NSLayoutConstraint activateConstraints:@[
        [self.dot.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2],
        [self.dot.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [self.statusLine.leadingAnchor constraintEqualToAnchor:self.dot.trailingAnchor constant:6],
        [self.statusLine.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [vin.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.statusLine.trailingAnchor constant:8],
        [vin.trailingAnchor constraintEqualToAnchor:renew.leadingAnchor constant:-2],
        [vin.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [renew.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [renew.centerYAnchor constraintEqualToAnchor:row.centerYAnchor]]];
    [self.stack addArrangedSubview:row];
    [self.stack setCustomSpacing:0 afterView:row];
}

static NSString *s_modelVin(UZVehicleStatus *s) {
    if (!s) return @"";
    if (s.vin.length > 6) return [s.vin substringFromIndex:s.vin.length - 6];
    return s.vin ?: @"";
}

- (void)refreshTapped {
    [[UZStore shared] refresh];
    self.statusLine.text = @"刷新中…";
}

#pragma mark - 仪表

- (void)hero:(UZVehicleStatus *)s data:(NSDictionary *)d {
    UIView *panel = UZPanel();
    BOOL has = s != nil;

    // 左：电量环
    UIView *left = [UIView new];
    left.translatesAutoresizingMaskIntoConstraints = NO;
    UZRingProgressView *ring = [[UZRingProgressView alloc] initWithFrame:CGRectZero];
    ring.translatesAutoresizingMaskIntoConstraints = NO;
    ring.progressColor = [UZTheme brand];
    ring.trackColor = [UZColorToken fillMuted];
    ring.lineWidth = 9;
    ring.progress = has ? s.soc / 100.0 : 0;
    [left addSubview:ring];

    UILabel *soc = UZNum(has ? [NSString stringWithFormat:@"%ld", (long)s.soc] : @"--",
                         30, UIFontWeightBold, [UZColorToken textPrimary]);
    soc.textAlignment = NSTextAlignmentCenter;
    UILabel *socUnit = UZTxt(@"电量 %", 10, UIFontWeightSemibold, [UZColorToken textTertiary]);
    socUnit.textAlignment = NSTextAlignmentCenter;
    [left addSubview:soc];
    [left addSubview:socUnit];
    [NSLayoutConstraint activateConstraints:@[
        [ring.centerXAnchor constraintEqualToAnchor:left.centerXAnchor],
        [ring.centerYAnchor constraintEqualToAnchor:left.centerYAnchor],
        [ring.widthAnchor constraintEqualToConstant:104],
        [ring.heightAnchor constraintEqualToConstant:104],
        [soc.centerXAnchor constraintEqualToAnchor:left.centerXAnchor],
        [soc.centerYAnchor constraintEqualToAnchor:left.centerYAnchor constant:-4],
        [socUnit.topAnchor constraintEqualToAnchor:soc.bottomAnchor constant:0],
        [socUnit.centerXAnchor constraintEqualToAnchor:left.centerXAnchor]]];

    UIView *div = UZHairlineV();
    UIView *right = [UIView new];
    right.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *k = UZMicro(@"总续航");
    UIStackView *bigRow = [UIStackView new];
    bigRow.axis = UILayoutConstraintAxisHorizontal;
    bigRow.alignment = UIStackViewAlignmentLastBaseline;
    bigRow.spacing = 4;
    bigRow.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *big = UZNum(has ? [NSString stringWithFormat:@"%ld", (long)s.totalRangeKm] : @"--",
                         34, UIFontWeightBold, [UZColorToken textPrimary]);
    [bigRow addArrangedSubview:big];
    [bigRow addArrangedSubview:UZTxt(@"km", 12, UIFontWeightMedium, [UZColorToken textTertiary])];

    UIView *bar = UZSplitBar(@[@(has ? s.electricRangeKm : 1), @(has ? s.fuelRangeKm : 1)],
                                             @[[UZTheme brand], [UZColorToken warn]], 5);

    UILabel *split = UZTxt(has ? [NSString stringWithFormat:@"纯电 %ld · 燃油 %ld km", (long)s.electricRangeKm, (long)s.fuelRangeKm]
                               : @"纯电 -- · 燃油 --",
                           11, UIFontWeightMedium, [UZColorToken textSecondary]);
    UILabel *foot = UZTxt(has ? [NSString stringWithFormat:@"剩电 %.1f kWh · 油量 %.1f L",
                                 s.remainingEnergyKWh, s.fuelEstimateL]
                              : @"—",
                          10, UIFontWeightRegular, [UZColorToken textTertiary]);

    [right addSubview:k];
    [right addSubview:bigRow];
    [right addSubview:bar];
    [right addSubview:split];
    [right addSubview:foot];
    [NSLayoutConstraint activateConstraints:@[
        [k.leadingAnchor constraintEqualToAnchor:right.leadingAnchor],
        [k.topAnchor constraintEqualToAnchor:right.topAnchor constant:6],
        [bigRow.leadingAnchor constraintEqualToAnchor:right.leadingAnchor],
        [bigRow.topAnchor constraintEqualToAnchor:k.bottomAnchor constant:2],
        [bar.leadingAnchor constraintEqualToAnchor:right.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:right.trailingAnchor],
        [bar.topAnchor constraintEqualToAnchor:bigRow.bottomAnchor constant:8],
        [split.leadingAnchor constraintEqualToAnchor:right.leadingAnchor],
        [split.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:6],
        [foot.leadingAnchor constraintEqualToAnchor:right.leadingAnchor],
        [foot.topAnchor constraintEqualToAnchor:split.bottomAnchor constant:2],
        [foot.trailingAnchor constraintLessThanOrEqualToAnchor:right.trailingAnchor]]];

    [panel addSubview:left];
    [panel addSubview:div];
    [panel addSubview:right];
    [NSLayoutConstraint activateConstraints:@[
        [left.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:6],
        [left.topAnchor constraintEqualToAnchor:panel.topAnchor],
        [left.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor],
        [left.widthAnchor constraintEqualToConstant:118],
        [div.leadingAnchor constraintEqualToAnchor:left.trailingAnchor constant:4],
        [div.topAnchor constraintEqualToAnchor:panel.topAnchor constant:16],
        [div.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-16],
        [right.leadingAnchor constraintEqualToAnchor:div.trailingAnchor constant:14],
        [right.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-14],
        [right.topAnchor constraintEqualToAnchor:panel.topAnchor constant:12],
        [right.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-12]]];

    [self addPanel:panel height:140];
}

#pragma mark - 胎压

- (void)tires:(NSDictionary *)d {
    NSDictionary *t = [CCEstimator tires:d];
    NSDictionary *w = t[@"sensors"];
    NSString *verdict = UZS(t[@"verdict"], @"状态未知");
    UIColor *tint = [UZColorToken ok];
    if ([verdict containsString:@"低"] || [verdict containsString:@"偏"] || [verdict containsString:@"大"])
        tint = [UZColorToken warn];

    [self.stack addArrangedSubview:UZSectionHead(@"胎压 / 原始返回值", t ? verdict : @"状态未知")];

    NSArray *keys = @[@"lf", @"rf", @"lr", @"rr"];
    NSArray *names = @[@"左前", @"右前", @"左后", @"右后"];
    NSMutableArray *items = [NSMutableArray array];
    for (NSUInteger i = 0; i < keys.count; i++) {
        NSDictionary *wh = w[keys[i]];
        double cold = UZN(wh[@"cold"]);
        NSNumber *temperature = [wh[@"temp"] isKindOfClass:NSNumber.class] ? wh[@"temp"] : nil;
        [items addObject:[UZStat key:names[i]
                               value:(cold > 0 ? [NSString stringWithFormat:@"%.0f", cold] : @"—")
                                unit:@"kPa"
                                foot:(temperature ? [NSString stringWithFormat:@"%.0f°C", temperature.doubleValue] : @"胎温 —")
                                tint:(cold > 0 ? tint : [UZColorToken textTertiary])]];
    }
    [self addPanel:UZStatGrid(items, 4, 64) height:64];
}

#pragma mark - 车身状态

- (void)bodyStatus:(NSDictionary *)d {
    if (![d isKindOfClass:NSDictionary.class]) d = @{};
    BOOL has = d.count > 0;
    NSArray *doors = @[d[@"leftFrontDoor"] ?: NSNull.null, d[@"rightFrontDoor"] ?: NSNull.null,
                       d[@"leftRearDoor"] ?: NSNull.null, d[@"rightRearDoor"] ?: NSNull.null];
    NSArray *winKeys = @[@"leftAnteriorWindowDegree", @"rightAnteriorWindowDegree",
                         @"leftRearWindowDegree", @"rightRearWindowDegree"];
    NSArray *winBoolKeys = @[@"diverWindow", @"passengerWindow", @"leftRearWindow", @"rightRearWindow"];
    NSMutableArray *degrees = [NSMutableArray array];
    for (NSUInteger i = 0; i < 4; i++) {
        id raw = d[winKeys[i]];
        double deg = UZN(raw);
        if (raw == nil && UZOn(d[winBoolKeys[i]])) deg = 100;
        [degrees addObject:@(MAX(0, MIN(100, deg)))];
    }
    NSInteger openDoors = 0;
    for (id v in doors) if (UZOn(v)) openDoors++;
    NSInteger openWins = 0;
    for (NSNumber *n in degrees) if (n.doubleValue > 0) openWins++;
    BOOL locked = UZOn(d[@"driverDoorLock"]);
    BOOL trunk = UZOn(d[@"trunk"]);
    BOOL roof = UZOn(d[@"sunroof"]);
    BOOL hood = UZOn(d[@"hood"]);

    NSString *summary = @"无数据";
    if (has) {
        summary = [NSString stringWithFormat:@"%@ · %@", locked ? @"已锁车" : @"未锁车",
                   (openDoors + openWins + (trunk ? 1 : 0)) > 0 ? @"有开启" : @"全部关闭"];
    }
    [self.stack addArrangedSubview:UZSectionHead(@"车门车窗", summary)];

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
        UIView *left = [self doorCell:names[r * 2] sub:subs[r * 2]
                                  door:UZOn(doors[r * 2]) win:[degrees[r * 2] doubleValue] has:has];
        UIView *right = [self doorCell:names[r * 2 + 1] sub:subs[r * 2 + 1]
                                   door:UZOn(doors[r * 2 + 1]) win:[degrees[r * 2 + 1] doubleValue] has:has];
        UIView *v = UZHairlineV();
        [row addSubview:left];
        [row addSubview:v];
        [row addSubview:right];
        [NSLayoutConstraint activateConstraints:@[
            [row.heightAnchor constraintEqualToConstant:62],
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
    [self addPanel:panel height:124.5];

    NSArray *detail = @[
        [UZStat key:@"车门锁" value:(has ? (locked ? @"已锁" : @"未锁") : @"—") unit:nil
               foot:nil tint:(has ? (locked ? [UZColorToken ok] : [UZColorToken warn]) : [UZColorToken textTertiary])],
        [UZStat key:@"尾门" value:(has ? (trunk ? @"开启" : @"关闭") : @"—") unit:nil
               foot:nil tint:(trunk ? [UZColorToken warn] : [UZColorToken textPrimary])],
        [UZStat key:@"天窗" value:(has ? (roof ? @"开启" : @"关闭") : @"—") unit:nil
               foot:nil tint:(roof ? [UZColorToken warn] : [UZColorToken textPrimary])],
        [UZStat key:@"前盖" value:(has ? (hood ? @"开启" : @"关闭") : @"—") unit:nil
               foot:nil tint:(hood ? [UZColorToken warn] : [UZColorToken textPrimary])]];
    [self addPanel:UZStatGrid(detail, 4, 54) height:54];
}

- (UIView *)doorCell:(NSString *)name sub:(NSString *)sub door:(BOOL)door win:(double)win has:(BOOL)has {
    UIView *cell = [UIView new];
    cell.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *n = UZTxt(name, 12, UIFontWeightSemibold, [UZColorToken textPrimary]);
    UILabel *s = UZTxt(sub, 8, UIFontWeightRegular, [UZColorToken textTertiary]);
    UILabel *d = UZTxt(has ? (door ? @"车门 开启" : @"车门 关闭") : @"车门 —",
                       10, UIFontWeightMedium,
                       door ? [UZColorToken warn] : [UZColorToken textSecondary]);
    UILabel *w = UZTxt(has ? [NSString stringWithFormat:@"车窗 %.0f%%", win] : @"车窗 —",
                       10, UIFontWeightMedium,
                       win > 0 ? [UZColorToken warn] : [UZColorToken textSecondary]);
    [cell addSubview:n]; [cell addSubview:s]; [cell addSubview:d]; [cell addSubview:w];
    [NSLayoutConstraint activateConstraints:@[
        [n.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:12],
        [n.topAnchor constraintEqualToAnchor:cell.topAnchor constant:9],
        [s.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-12],
        [s.firstBaselineAnchor constraintEqualToAnchor:n.firstBaselineAnchor],
        [d.leadingAnchor constraintEqualToAnchor:n.leadingAnchor],
        [d.topAnchor constraintEqualToAnchor:n.bottomAnchor constant:7],
        [w.leadingAnchor constraintEqualToAnchor:d.leadingAnchor],
        [w.topAnchor constraintEqualToAnchor:d.bottomAnchor constant:4]]];
    return cell;
}

#pragma mark - 品牌头与温度

- (void)brandHeader:(UZVehicleStatus *)s {
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *brand = UZTxt(@"CarDeck", 30, UIFontWeightBold, [UZColorToken textPrimary]);
    UILabel *sub = UZTxt([NSString stringWithFormat:@"车况台 · %@", (s.model.length ? s.model : @"实时车辆数据")],
                         10, UIFontWeightMedium, [UZColorToken textTertiary]);
    UILabel *fresh = UZTxt([self freshText], 9, UIFontWeightMedium, [UZColorToken textTertiary]);
    fresh.textAlignment = NSTextAlignmentRight;
    [box addSubview:brand]; [box addSubview:sub]; [box addSubview:fresh];
    [NSLayoutConstraint activateConstraints:@[
        [box.heightAnchor constraintEqualToConstant:55],
        [brand.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:2],
        [brand.topAnchor constraintEqualToAnchor:box.topAnchor constant:2],
        [sub.leadingAnchor constraintEqualToAnchor:brand.leadingAnchor],
        [sub.topAnchor constraintEqualToAnchor:brand.bottomAnchor constant:1],
        [fresh.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-2],
        [fresh.firstBaselineAnchor constraintEqualToAnchor:brand.firstBaselineAnchor]]];
    [self.stack addArrangedSubview:box];
    [self.stack setCustomSpacing:2 afterView:box];
}

- (void)tempBand:(UZVehicleStatus *)s {
    UIView *panel = UZPanel();
    NSArray *labels = @[@"车内", @"设定", @"车外"];
    NSArray *values = @[
        s ? (s.cabinTemp > 0 ? [NSString stringWithFormat:@"%.0f", s.cabinTemp] : @"--") : @"--",
        s ? (s.acSetTemp > 0 ? [NSString stringWithFormat:@"%.1f", s.acSetTemp] : @"--") : @"--",
        s ? (s.outsideTemp > 0 ? [NSString stringWithFormat:@"%.0f", s.outsideTemp] : @"--") : @"--"];
    NSArray *units = @[@"°C", @"°", @"°C"];
    UIView *prev = nil;
    for (NSInteger i = 0; i < 3; i++) {
        UIView *cell = [UIView new];
        cell.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *l = UZTxt(labels[i], 8.5, UIFontWeightMedium, [UZColorToken textTertiary]);
        UILabel *v = UZNum(values[i], (i == 1 ? 16 : 30), UIFontWeightSemibold, [UZColorToken textPrimary]);
        UILabel *u = UZTxt(units[i], 9, UIFontWeightMedium, [UZColorToken textTertiary]);
        [cell addSubview:l]; [cell addSubview:v]; [cell addSubview:u];
        [NSLayoutConstraint activateConstraints:@[
            [l.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:14],
            [l.topAnchor constraintEqualToAnchor:cell.topAnchor constant:10],
            [v.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:14],
            [v.topAnchor constraintEqualToAnchor:l.bottomAnchor constant:5],
            [u.leadingAnchor constraintEqualToAnchor:v.trailingAnchor constant:2],
            [u.lastBaselineAnchor constraintEqualToAnchor:v.lastBaselineAnchor]]];
        [panel addSubview:cell];
        if (prev) {
            UIView *h = UZHairlineV();
            [panel addSubview:h];
            [NSLayoutConstraint activateConstraints:@[
                [h.leadingAnchor constraintEqualToAnchor:prev.trailingAnchor],
                [h.widthAnchor constraintEqualToConstant:0.5],
                [h.topAnchor constraintEqualToAnchor:panel.topAnchor constant:12],
                [h.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-12],
                [cell.leadingAnchor constraintEqualToAnchor:h.trailingAnchor]]];
        } else {
            [cell.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor].active = YES;
        }
        [NSLayoutConstraint activateConstraints:@[
            [cell.topAnchor constraintEqualToAnchor:panel.topAnchor],
            [cell.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor]]];
        if (prev) [cell.widthAnchor constraintEqualToAnchor:prev.widthAnchor].active = YES;
        prev = cell;
    }
    [NSLayoutConstraint activateConstraints:@[
        [prev.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor]]];
    [self addPanel:panel height:76];
}

#pragma mark - 快捷控车

- (void)quickControl {
    UIView *head = [UIView new];
    head.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *sh = UZSectionHead(@"快捷控车", nil);
    [head addSubview:sh];
    UIButton *all = [UIButton buttonWithType:UIButtonTypeSystem];
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [all setTitle:@"全部 ›" forState:UIControlStateNormal];
    all.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    [all setTitleColor:[UZTheme brand] forState:UIControlStateNormal];
    [all addTarget:self action:@selector(goControl) forControlEvents:UIControlEventTouchUpInside];
    [head addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [head.heightAnchor constraintEqualToConstant:22],
        [sh.leadingAnchor constraintEqualToAnchor:head.leadingAnchor],
        [sh.trailingAnchor constraintEqualToAnchor:head.trailingAnchor],
        [sh.topAnchor constraintEqualToAnchor:head.topAnchor],
        [sh.bottomAnchor constraintEqualToAnchor:head.bottomAnchor],
        [all.trailingAnchor constraintEqualToAnchor:head.trailingAnchor],
        [all.centerYAnchor constraintEqualToAnchor:head.centerYAnchor]]];
    [self.stack addArrangedSubview:head];

    NSArray *defs = @[@[@"lock.fill", @"锁车", @"LockDoor"],
                      @[@"lock.open.fill", @"解锁", @"UnLockDoor"],
                      @[@"snowflake", @"空调", @"OpenAir"],
                      @[@"lightbulb.fill", @"闪灯", @"FlashLight"],
                      @[@"bag", @"尾门", @"OpenTrunk"]];
    NSMutableArray *views = [NSMutableArray array];
    for (NSArray *def in defs) {
        [views addObject:[self quickButton:def[0] title:def[1] cmd:def[2]]];
    }
    UIView *row = [self rowOf:views spacing:8];
    [row.heightAnchor constraintEqualToConstant:70].active = YES;
    [self.stack addArrangedSubview:row];
    [self.stack setCustomSpacing:4 afterView:row];
}

- (UIControl *)quickButton:(NSString *)symbol title:(NSString *)title cmd:(NSString *)cmd {
    UIControl *c = [UIControl new];
    c.translatesAutoresizingMaskIntoConstraints = NO;
    c.backgroundColor = [UZColorToken surface];
    c.layer.cornerRadius = 12;
    c.layer.cornerCurve = kCACornerCurveContinuous;
    c.layer.borderWidth = 1.0 / [UIScreen mainScreen].scale;
    c.layer.borderColor = [UZColorToken separator].CGColor;
    c.tag = [self tagForCmd:cmd];

    UIImageView *ic = UZSymbol(symbol, [UZTheme brand], 19);
    UILabel *l = UZTxt(title, 11, UIFontWeightMedium, [UZColorToken textSecondary]);
    [c addSubview:ic];
    [c addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [ic.centerXAnchor constraintEqualToAnchor:c.centerXAnchor],
        [ic.topAnchor constraintEqualToAnchor:c.topAnchor constant:12],
        [l.centerXAnchor constraintEqualToAnchor:c.centerXAnchor],
        [l.topAnchor constraintEqualToAnchor:ic.bottomAnchor constant:5]]];
    [c addTarget:self action:@selector(quickTapped:) forControlEvents:UIControlEventTouchUpInside];
    return c;
}

- (NSInteger)tagForCmd:(NSString *)cmd {
    static NSArray *cmds;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cmds = @[@"LockDoor", @"UnLockDoor", @"OpenAir", @"FlashLight", @"OpenTrunk"]; });
    return [cmds indexOfObject:cmd];
}

- (void)quickTapped:(UIControl *)c {
    NSArray *cmds = @[@"LockDoor", @"UnLockDoor", @"OpenAir", @"FlashLight", @"OpenTrunk"];
    if (c.tag < 0 || c.tag >= (NSInteger)cmds.count) return;
    if (![CCControl hasPin]) {
        self.statusLine.text = @"未设控车码，去「我的 → 连接与凭据」设置";
        self.statusLine.textColor = [UZColorToken warn];
        return;
    }
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [h impactOccurred];
    NSString *cmd = cmds[c.tag];
    self.statusLine.text = [NSString stringWithFormat:@"下发 %@ …", UZDashCmdName(cmd)];
    self.statusLine.textColor = [UZColorToken textSecondary];
    __weak typeof(self) w = self;
    [CCControl run:cmd type:cmd air:nil completion:^(NSString *m, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            w.statusLine.text = m ?: (e ? e.localizedDescription : @"已下发");
            w.statusLine.textColor = e ? [UZColorToken danger] : [UZColorToken ok];
            if (!e) {
                UINotificationFeedbackGenerator *n = [UINotificationFeedbackGenerator new];
                [n notificationOccurred:UINotificationFeedbackTypeSuccess];
            }
        });
    }];
}

- (void)goControl {
    self.tabBarController.selectedIndex = 2;
}

#pragma mark - 里程

- (void)mileage:(UZVehicleStatus *)s {
    NSDictionary *m = [CCEstimator maintenance:[UZStore shared].data];
    NSString *left = s.serviceLeftKm > 0 ? [NSString stringWithFormat:@"%ld", (long)s.serviceLeftKm] : @"—";
    NSMutableArray *items = [NSMutableArray array];
    [items addObject:[UZStat key:@"总里程" value:(s.odometerKm > 0 ? [NSString stringWithFormat:@"%ld", (long)s.odometerKm] : @"—")
                            unit:@"km" foot:(m[@"next"] ? [NSString stringWithFormat:@"下次 %@ km", m[@"next"]] : nil)
                            tint:[UZColorToken textPrimary]]];
    [items addObject:[UZStat key:@"距保养" value:left unit:@"km"
                            foot:(s.serviceLeftDays > 0 ? [NSString stringWithFormat:@"约 %ld 天", (long)s.serviceLeftDays] : nil)
                            tint:[UZColorToken textPrimary]]];
    [items addObject:[UZStat key:@"百公里油耗"
                            value:(s.consumptionPer100 > 0 ? [NSString stringWithFormat:@"%.1f", s.consumptionPer100] : @"—")
                             unit:@"L" foot:(s.fuelRangeKm > 0 ? [NSString stringWithFormat:@"油续航 %ld km", (long)s.fuelRangeKm] : nil)
                             tint:[UZColorToken textPrimary]]];
    [self addPanel:UZStatGrid(items, 3, 66) height:66];
}

- (void)footer:(UZVehicleStatus *)s {
    if (!s) return;
    UILabel *l = UZTxt([NSString stringWithFormat:@"12V %.1f V · 卫星 %ld 颗 · 信号 %ld dBm · 每 60 秒自动刷新",
                        s.auxVoltage, (long)s.satelliteCount, (long)s.signalDbm],
                       10, UIFontWeightRegular, [UZColorToken textTertiary]);
    l.numberOfLines = 1;
    l.adjustsFontSizeToFitWidth = YES;
    [self.stack addArrangedSubview:l];
    [self.stack setCustomSpacing:0 afterView:l];
}

@end
