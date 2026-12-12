#import "UZOverviewViewController.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZStore.h"
#import "UZFieldMap.h"
#import "CCControl.h"
#import <objc/runtime.h>
#import "CCEstimator.h"
#import "ControlVC.h"
#import "CCTile.h"

static double N(id v) { return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0; }
static BOOL On(id v) { return N(v) != 0; }

@interface UZOverviewViewController ()
@property (nonatomic, strong) UZVehicleStatus *fallback;
@end

@implementation UZOverviewViewController

- (instancetype)initWithStatus:(UZVehicleStatus *)status {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _fallback = status;
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"首页"
                                                        image:[UIImage systemImageNamed:@"house"]
                                                selectedImage:[UIImage systemImageNamed:@"house.fill"]];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuild)
                                                 name:UZStoreDidUpdateNotification object:nil];
}

- (UZVehicleStatus *)model { return [UZStore shared].status ?: self.fallback; }

- (void)rebuild {
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];
    UZVehicleStatus *s = [self model];
    NSDictionary *d = [UZStore shared].data;
    [self addHeader:@"首页" subtitle:nil];
    [self hero:s data:d];
    [self tiresCard:s data:d];
    [self addGroupTitle:@"控车" topGap:10];
    [self controlGrid];
}

/// 胎压大卡片：四轮 2×2，带胎温与告警色
- (void)tiresCard:(UZVehicleStatus *)s data:(NSDictionary *)d {
    [self addGroupTitle:@"胎压" topGap:10];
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
                                    bad ? [UZColorToken warn] : [UZColorToken brandDeep], NO)];
    }
    [self.stack addArrangedSubview:[self rowOf:@[tiles[0], tiles[1]]]];
    [self.stack addArrangedSubview:[self rowOf:@[tiles[2], tiles[3]]]];
}

- (void)controlGrid {
    NSArray *rows = @[@[@[@"锁车", @"lock.fill", @"LockDoor"], @[@"解锁", @"lock.open.fill", @"UnLockDoor"]],
                      @[@[@"开空调", @"snowflake", @"OpenAir"], @[@"关空调", @"power", @"CloseAir"]],
                      @[@[@"开窗", @"arrow.up.square", @"OpenWindow"], @[@"关窗", @"arrow.down.square", @"CloseWindow"]],
                      @[@[@"开尾门", @"bag", @"OpenTrunk"], @[@"关尾门", @"bag.badge.minus", @"CloseTrunk"]],
                      @[@[@"闪灯", @"lightbulb.fill", @"FlashLight"], @[@"鸣笛", @"speaker.wave.2.fill", @"Whistle"]]];
    for (NSArray *pair in rows) {
        NSMutableArray *views = [NSMutableArray array];
        for (NSArray *it in pair) {
            CCTile *t = [CCTile title:it[0] symbol:it[1] cmd:it[2]];
            [t addTarget:self action:@selector(cmdTapped:) forControlEvents:UIControlEventTouchUpInside];
            [views addObject:t];
        }
        [self.stack addArrangedSubview:[self rowOf:views]];
    }
    UIButton *more = [UIButton buttonWithType:UIButtonTypeSystem];
    [more setTitle:@"全部指令（天窗 / 寻车 / 自检）›" forState:UIControlStateNormal];
    more.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [more setTitleColor:[UZColorToken brandDeep] forState:UIControlStateNormal];
    more.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [more addTarget:self action:@selector(goControl) forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:more];
}

- (void)cmdTapped:(CCTile *)t {
    [CCControl run:t.cmd type:t.cmd air:nil completion:^(NSString *m, NSError *e) { }];
}

- (void)goControl {
    [self.navigationController pushViewController:[ControlVC new] animated:YES];
}

#pragma mark - Hero

- (void)hero:(UZVehicleStatus *)s data:(NSDictionary *)d {
    UIView *hero = UZHero();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 0;
    col.translatesAutoresizingMaskIntoConstraints = NO;

    // 第一行
    UIStackView *top = [UIStackView new];
    top.axis = UILayoutConstraintAxisHorizontal;
    top.alignment = UIStackViewAlignmentCenter;
    top.spacing = 8;
    top.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *names = [UIStackView new];
    names.axis = UILayoutConstraintAxisVertical;
    names.spacing = 2;
    names.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *name = UZLabel(s.model ?: @"我的车", [UIFont systemFontOfSize:21 weight:UIFontWeightBold], UIColor.whiteColor);
    name.numberOfLines = 1;
    name.adjustsFontSizeToFitWidth = YES;
    name.minimumScaleFactor = 0.7;
    [names addArrangedSubview:name];
    [names addArrangedSubview:UZLabel(s.vin.length > 6 ? [s.vin substringFromIndex:s.vin.length - 6] : @"—",
                                      [UIFont systemFontOfSize:11 weight:UIFontWeightRegular],
                                      [UIColor colorWithWhite:1 alpha:0.7])];
    [top addArrangedSubview:names];

    UIView *sp = [UIView new];
    [sp setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [top addArrangedSubview:sp];

    NSString *lockText = [[UZFieldMap shared] labelFor:@"driverDoorLock" raw:d[@"driverDoorLock"]
                                              fallback:(On(d[@"driverDoorLock"]) ? @"已锁" : @"未锁")];
    BOOL locked = [[[UZFieldMap shared] labelFor:@"driverDoorLock" raw:d[@"driverDoorLock"] fallback:@""] length]
        ? [[[UZFieldMap shared] labelFor:@"driverDoorLock" raw:d[@"driverDoorLock"] fallback:@""] containsString:@"锁"]
          && ![[[UZFieldMap shared] labelFor:@"driverDoorLock" raw:d[@"driverDoorLock"] fallback:@""] containsString:@"未"]
        : On(d[@"driverDoorLock"]);
    UIView *badge = [UIView new];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.backgroundColor = locked ? [UIColor colorWithWhite:1 alpha:0.22]
                                   : [UIColor colorWithRed:1 green:0.72 blue:0.28 alpha:0.42];
    badge.layer.cornerRadius = 13;
    UILabel *bl = UZLabel(lockText, [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold], UIColor.whiteColor);
    bl.numberOfLines = 1;
    [badge addSubview:bl];
    [NSLayoutConstraint activateConstraints:@[
        [bl.leadingAnchor constraintEqualToAnchor:badge.leadingAnchor constant:11],
        [bl.trailingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:-11],
        [bl.topAnchor constraintEqualToAnchor:badge.topAnchor constant:5],
        [bl.bottomAnchor constraintEqualToAnchor:badge.bottomAnchor constant:-5]]];
    [top addArrangedSubview:badge];
    [col addArrangedSubview:top];
    [col setCustomSpacing:14 afterView:top];

    // 续航
    [col addArrangedSubview:UZLabel(@"预计续航里程", [UIFont systemFontOfSize:12], [UIColor colorWithWhite:1 alpha:0.82])];
    UIStackView *numRow = [UIStackView new];
    numRow.axis = UILayoutConstraintAxisHorizontal;
    numRow.alignment = UIStackViewAlignmentLastBaseline;
    numRow.spacing = 5;
    numRow.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *big = UZLabel([NSString stringWithFormat:@"%ld", (long)s.totalRangeKm],
                           [UIFont monospacedDigitSystemFontOfSize:54 weight:UIFontWeightBold], UIColor.whiteColor);
    big.numberOfLines = 1;
    big.adjustsFontSizeToFitWidth = YES;
    big.minimumScaleFactor = 0.5;
    [big setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [numRow addArrangedSubview:big];
    [numRow addArrangedSubview:UZLabel(@"km", [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold],
                                       [UIColor colorWithWhite:1 alpha:0.8])];
    UIView *sp2 = [UIView new];
    [sp2 setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [numRow addArrangedSubview:sp2];
    UILabel *soc = UZLabel([NSString stringWithFormat:@"%ld%%", (long)s.soc],
                           [UIFont monospacedDigitSystemFontOfSize:28 weight:UIFontWeightBold], UIColor.whiteColor);
    soc.textAlignment = NSTextAlignmentRight;
    [numRow addArrangedSubview:soc];
    [col addArrangedSubview:numRow];
    [col setCustomSpacing:8 afterView:numRow];

    [col addArrangedSubview:UZLabel([NSString stringWithFormat:@"电 %ld km · 油 %ld km",
                                     (long)s.electricRangeKm, (long)s.fuelRangeKm],
                                    [UIFont systemFontOfSize:11.5], [UIColor colorWithWhite:1 alpha:0.78])];

    // 进度条
    UIView *track = [UIView new];
    track.translatesAutoresizingMaskIntoConstraints = NO;
    track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
    track.layer.cornerRadius = 3;
    [track.heightAnchor constraintEqualToConstant:6].active = YES;
    UIView *fill = [UIView new];
    fill.translatesAutoresizingMaskIntoConstraints = NO;
    fill.backgroundColor = UIColor.whiteColor;
    fill.layer.cornerRadius = 3;
    [track addSubview:fill];
    double p = MAX(0.03, MIN(1.0, s.soc / 100.0));
    [NSLayoutConstraint activateConstraints:@[
        [fill.leadingAnchor constraintEqualToAnchor:track.leadingAnchor],
        [fill.topAnchor constraintEqualToAnchor:track.topAnchor],
        [fill.bottomAnchor constraintEqualToAnchor:track.bottomAnchor],
        [fill.widthAnchor constraintEqualToAnchor:track.widthAnchor multiplier:p]]];
    UIStackView *barWrap = [UIStackView new];
    barWrap.axis = UILayoutConstraintAxisVertical;
    barWrap.translatesAutoresizingMaskIntoConstraints = NO;
    [barWrap addArrangedSubview:track];
    [col addArrangedSubview:barWrap];
    [col setCustomSpacing:10 afterView:barWrap];

    NSString *foot = s.chargingOn ? [NSString stringWithFormat:@"充电中 · %.1f kW", s.chargePowerKw]
                                 : (s.lastUpdatedAt ? [NSString stringWithFormat:@"更新于 %@", [self clock:s.lastUpdatedAt]] : @"—");
    [col addArrangedSubview:UZLabel(foot, [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold],
                                    [UIColor colorWithWhite:1 alpha:0.92])];

    [hero.heightAnchor constraintEqualToConstant:214].active = YES;
    UZPin(col, hero, 18);
    [self.stack addArrangedSubview:hero];
}

#pragma mark - 快捷操作

- (void)summaryCard:(UZVehicleStatus *)s data:(NSDictionary *)d {
    UIView *card = UZGlass();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 12;
    col.translatesAutoresizingMaskIntoConstraints = NO;

    NSString *lock = [[UZFieldMap shared] labelFor:@"driverDoorLock" raw:d[@"driverDoorLock"]
                                          fallback:(On(d[@"driverDoorLock"]) ? @"已锁" : @"未锁")];
    double avg = (s.tpFrontLeft + s.tpFrontRight + s.tpRearLeft + s.tpRearRight) / 4.0;
    NSArray *rows = @[
        @[@"车门", lock],
        @[@"四轮胎压", avg > 0 ? [NSString stringWithFormat:@"%.0f kPa", avg] : @"—"],
        @[@"距下次保养", s.serviceLeftKm > 0 ? [NSString stringWithFormat:@"%ld km", (long)s.serviceLeftKm] : @"—"],
        @[@"总里程", [NSString stringWithFormat:@"%ld km", (long)s.odometerKm]],
    ];
    for (NSUInteger i = 0; i < rows.count; i++) {
        UIStackView *line = [UIStackView new];
        line.axis = UILayoutConstraintAxisHorizontal;
        line.spacing = 8;
        line.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *k = UZLabel(rows[i][0], [UIFont systemFontOfSize:13.5], [UZColorToken textSecondary]);
        UILabel *v = UZLabel(rows[i][1], [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold],
                             [UZColorToken textPrimary]);
        v.textAlignment = NSTextAlignmentRight;
        UIView *sp = [UIView new];
        [sp setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        [line addArrangedSubview:k];
        [line addArrangedSubview:sp];
        [line addArrangedSubview:v];
        [col addArrangedSubview:line];
    }
    [card.heightAnchor constraintEqualToConstant:rows.count * 32 + 32].active = YES;
    UZPin(col, card, 16);
    [self.stack addArrangedSubview:card];

    UIButton *go = [UIButton buttonWithType:UIButtonTypeSystem];
    [go setTitle:@"前往控车 ›" forState:UIControlStateNormal];
    go.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    [go setTitleColor:[UZColorToken brandDeep] forState:UIControlStateNormal];
    go.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [go addTarget:self action:@selector(goControl) forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:go];
}

- (NSString *)clock:(NSDate *)d {
    static NSDateFormatter *f; static dispatch_once_t o;
    dispatch_once(&o, ^{ f = [NSDateFormatter new]; f.dateFormat = @"MM-dd HH:mm"; });
    return [f stringFromDate:d];
}

@end
