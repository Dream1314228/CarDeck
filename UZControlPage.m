#import "UZControlPage.h"
#import "UZStore.h"
#import "CCControl.h"
#import "CCAPI.h"
#import "SettingsVC.h"
#import "UZTheme.h"

static NSString *const kCmds[] = {
    @"LockDoor", @"UnLockDoor", @"OpenWindow", @"CloseWindow", @"WindowSlit",
    @"OpenAir", @"CloseAir", @"FlashLight", @"Whistle", @"SkyWindowLiftUp",
    @"CloseDormer", @"OpenTrunk", @"CloseTrunk", @"RemoteSearchCar", @"SkyWindowLiftUp"
};

static NSString *UZCmdName(NSString *c) {
    NSDictionary *m = @{@"LockDoor": @"锁车", @"UnLockDoor": @"解锁", @"OpenWindow": @"开窗",
                        @"CloseWindow": @"关窗", @"WindowSlit": @"留缝", @"OpenAir": @"开空调",
                        @"CloseAir": @"关空调", @"FlashLight": @"闪灯", @"Whistle": @"鸣笛",
                        @"SkyWindowLiftUp": @"天窗上翘", @"CloseDormer": @"关天窗",
                        @"OpenTrunk": @"开尾门", @"CloseTrunk": @"关尾门",
                        @"RemoteSearchCar": @"寻车"};
    return m[c] ?: c;
}

@interface UZControlPage ()
@property (nonatomic, assign) NSInteger temp;
@property (nonatomic, assign) NSInteger wind;
@property (nonatomic, assign) NSInteger mode;
@property (nonatomic, strong) UILabel *resultLabel;
@property (nonatomic, strong) UIView *resultDot;
@property (nonatomic, strong) UIStackView *gridStack;
@property (nonatomic, strong) UILabel *tempValue, *windValue, *modeValue;
@property (nonatomic, assign) BOOL busy;
@end

@implementation UZControlPage

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        UIImage *ic = [UIImage systemImageNamed:@"key.fill"];
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"控车" image:ic selectedImage:ic];
        _temp = 24; _wind = 3; _mode = 1;
    }
    return self;
}

- (void)rebuild {
    [self reset];
    UZVehicleStatus *s = [UZStore shared].status;
    [self headerTitle:@"控车" meta:(s ? (s.online ? @"车机在线" : @"车机离线") : @"未连接")];
    [self resultBar];
    [self airPanel:s];
    [self commandGrid];
    UILabel *note = UZTxt(@"指令经云端下发，一般 5–15 秒到达车机；失败会自动重试一次。",
                          10, UIFontWeightRegular, [UZColorToken textTertiary]);
    note.numberOfLines = 0;
    [self.stack addArrangedSubview:note];
    [self.stack setCustomSpacing:0 afterView:note];
}

#pragma mark - 结果条

- (void)resultBar {
    UIView *panel = UZPanel();
    panel.layer.cornerRadius = 10;
    self.resultDot = UZDot([UZColorToken textTertiary], 7);
    self.resultLabel = UZTxt([CCControl hasPin] ? @"就绪，等待指令" : @"未设置控车码，指令将被拦截",
                             12, UIFontWeightMedium,
                             [CCControl hasPin] ? [UZColorToken textSecondary] : [UZColorToken warn]);
    UIButton *test = [UIButton buttonWithType:UIButtonTypeSystem];
    test.translatesAutoresizingMaskIntoConstraints = NO;
    [test setTitle:@"连通自检" forState:UIControlStateNormal];
    test.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    [test setTitleColor:[UZTheme brand] forState:UIControlStateNormal];
    [test addTarget:self action:@selector(selfTestTapped) forControlEvents:UIControlEventTouchUpInside];

    [panel addSubview:self.resultDot];
    [panel addSubview:self.resultLabel];
    [panel addSubview:test];
    [NSLayoutConstraint activateConstraints:@[
        [self.resultDot.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:12],
        [self.resultDot.centerYAnchor constraintEqualToAnchor:panel.centerYAnchor],
        [self.resultLabel.leadingAnchor constraintEqualToAnchor:self.resultDot.trailingAnchor constant:7],
        [self.resultLabel.centerYAnchor constraintEqualToAnchor:panel.centerYAnchor],
        [self.resultLabel.trailingAnchor constraintLessThanOrEqualToAnchor:test.leadingAnchor constant:-8],
        [test.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-10],
        [test.centerYAnchor constraintEqualToAnchor:panel.centerYAnchor]]];
    [self addPanel:panel height:34];
}

- (void)setResult:(NSString *)text color:(UIColor *)color dot:(UIColor *)dotColor {
    self.resultLabel.text = text;
    self.resultLabel.textColor = color;
    self.resultDot.backgroundColor = dotColor;
    self.gridStack.alpha = self.busy ? 0.5 : 1;
}

#pragma mark - 空调

- (void)airPanel:(UZVehicleStatus *)s {
    [self.stack addArrangedSubview:UZSectionHead(@"空调", nil)];
    UIView *panel = UZPanel();
    UIView *head = UZMicro(@"设定");
    UILabel *state = UZTxt((s && s.acSetTemp > 0) ? [NSString stringWithFormat:@"车机 %.0f°C", s.acSetTemp] : @"车机未开启",
                           11, UIFontWeightMedium, [UZColorToken textTertiary]);
    [panel addSubview:head];
    [panel addSubview:state];

    UILabel *tv = nil, *wv = nil, *mv = nil;
    UIView *t = [self stepper:@"温度" valueLabel:&tv text:[NSString stringWithFormat:@"%ld°C", (long)self.temp]
                        minus:@selector(tempMinus) plus:@selector(tempPlus)];
    UIView *w = [self stepper:@"风量" valueLabel:&wv text:[NSString stringWithFormat:@"%ld 档", (long)self.wind]
                        minus:@selector(windMinus) plus:@selector(windPlus)];
    UIView *m = [self stepper:@"模式" valueLabel:&mv text:[self modeName]
                        minus:@selector(modeMinus) plus:@selector(modePlus)];
    self.tempValue = tv; self.windValue = wv; self.modeValue = mv;

    UIStackView *steps = [UIStackView new];
    steps.axis = UILayoutConstraintAxisHorizontal;
    steps.spacing = 8;
    steps.distribution = UIStackViewDistributionFillEqually;
    steps.translatesAutoresizingMaskIntoConstraints = NO;
    [steps addArrangedSubview:t];
    [steps addArrangedSubview:w];
    [steps addArrangedSubview:m];

    UIButton *on = [UIButton buttonWithType:UIButtonTypeSystem];
    on.translatesAutoresizingMaskIntoConstraints = NO;
    [on setTitle:@"开启空调" forState:UIControlStateNormal];
    on.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [on setTitleColor:[UZTheme onBrand] forState:UIControlStateNormal];
    on.backgroundColor = [UZTheme brand];
    on.layer.cornerRadius = 10;
    on.layer.cornerCurve = kCACornerCurveContinuous;
    [on addTarget:self action:@selector(airOn) forControlEvents:UIControlEventTouchUpInside];

    UIButton *off = [UIButton buttonWithType:UIButtonTypeSystem];
    off.translatesAutoresizingMaskIntoConstraints = NO;
    [off setTitle:@"关闭" forState:UIControlStateNormal];
    off.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [off setTitleColor:[UZColorToken textSecondary] forState:UIControlStateNormal];
    off.backgroundColor = [UZColorToken fillMuted];
    off.layer.cornerRadius = 10;
    [off addTarget:self action:@selector(airOff) forControlEvents:UIControlEventTouchUpInside];

    [panel addSubview:steps];
    [panel addSubview:on];
    [panel addSubview:off];
    [NSLayoutConstraint activateConstraints:@[
        [head.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:14],
        [head.topAnchor constraintEqualToAnchor:panel.topAnchor constant:12],
        [state.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-14],
        [state.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [steps.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:12],
        [steps.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-12],
        [steps.topAnchor constraintEqualToAnchor:head.bottomAnchor constant:8],
        [steps.heightAnchor constraintEqualToConstant:54],
        [on.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:12],
        [on.topAnchor constraintEqualToAnchor:steps.bottomAnchor constant:8],
        [on.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-12],
        [on.heightAnchor constraintEqualToConstant:40],
        [off.leadingAnchor constraintEqualToAnchor:on.trailingAnchor constant:8],
        [off.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-12],
        [off.topAnchor constraintEqualToAnchor:on.topAnchor],
        [off.heightAnchor constraintEqualToAnchor:on.heightAnchor],
        [on.widthAnchor constraintEqualToAnchor:off.widthAnchor multiplier:1.6]]];
    [self.stack addArrangedSubview:panel];
}

- (NSString *)modeName {
    NSArray *names = @[@"自动", @"制冷", @"送风"];
    if (self.mode < 0 || self.mode >= (NSInteger)names.count) return @"—";
    return names[self.mode];
}

- (UIView *)stepper:(NSString *)title valueLabel:(UILabel **)outLabel text:(NSString *)text
              minus:(SEL)minus plus:(SEL)plus {
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = [UZColorToken fillMuted];
    box.layer.cornerRadius = 10;

    UILabel *k = UZMicro(title);
    UILabel *v = UZNum(text, 15, UIFontWeightSemibold, [UZColorToken textPrimary]);
    v.textAlignment = NSTextAlignmentCenter;

    UIButton *(^mk)(NSString *) = ^UIButton *(NSString *sym) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b setImage:[UIImage systemImageNamed:sym] forState:UIControlStateNormal];
        b.tintColor = [UZTheme brand];
        return b;
    };
    UIButton *m = mk(@"minus"), *p = mk(@"plus");
    [m addTarget:self action:minus forControlEvents:UIControlEventTouchUpInside];
    [p addTarget:self action:plus forControlEvents:UIControlEventTouchUpInside];

    [box addSubview:k];
    [box addSubview:m];
    [box addSubview:v];
    [box addSubview:p];
    [NSLayoutConstraint activateConstraints:@[
        [k.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:8],
        [k.topAnchor constraintEqualToAnchor:box.topAnchor constant:6],
        [m.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:2],
        [m.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-6],
        [m.widthAnchor constraintEqualToConstant:24],
        [m.heightAnchor constraintEqualToConstant:24],
        [p.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-2],
        [p.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-6],
        [p.widthAnchor constraintEqualToConstant:24],
        [p.heightAnchor constraintEqualToConstant:24],
        [v.leadingAnchor constraintEqualToAnchor:m.trailingAnchor constant:1],
        [v.trailingAnchor constraintEqualToAnchor:p.leadingAnchor constant:-1],
        [v.centerYAnchor constraintEqualToAnchor:m.centerYAnchor]]];
    if (outLabel) *outLabel = v;
    return box;
}

- (void)tempMinus { self.temp = MAX(16, self.temp - 1); [self syncAir]; }
- (void)tempPlus  { self.temp = MIN(32, self.temp + 1); [self syncAir]; }
- (void)windMinus { self.wind = MAX(1, self.wind - 1); [self syncAir]; }
- (void)windPlus  { self.wind = MIN(7, self.wind + 1); [self syncAir]; }
- (void)modeMinus { self.mode = MAX(0, self.mode - 1); [self syncAir]; }
- (void)modePlus  { self.mode = MIN(2, self.mode + 1); [self syncAir]; }

- (void)syncAir {
    self.tempValue.text = [NSString stringWithFormat:@"%ld°C", (long)self.temp];
    self.windValue.text = [NSString stringWithFormat:@"%ld 档", (long)self.wind];
    self.modeValue.text = [self modeName];
    UISelectionFeedbackGenerator *g = [UISelectionFeedbackGenerator new];
    [g selectionChanged];
}

#pragma mark - 指令格栅

- (void)commandGrid {
    [self.stack addArrangedSubview:UZSectionHead(@"全部指令", @"15 项 · 点按即下发")];

    NSArray *defs = @[@[@"lock.fill", @"锁车"], @[@"lock.open.fill", @"解锁"],
                      @[@"arrow.up.square", @"开窗"], @[@"arrow.down.square", @"关窗"],
                      @[@"rectangle.compress.vertical", @"留缝"], @[@"snowflake", @"开空调"],
                      @[@"wind", @"关空调"], @[@"lightbulb.fill", @"闪灯"],
                      @[@"speaker.wave.2.fill", @"鸣笛"], @[@"sun.max", @"开天窗"],
                      @[@"sun.min", @"关天窗"], @[@"bag", @"开尾门"],
                      @[@"bag.badge.minus", @"关尾门"], @[@"location.fill", @"寻车"],
                      @[@"arrow.up.to.line", @"天窗上翘"]];
    UIView *panel = UZPanel();
    self.gridStack = [UIStackView new];
    self.gridStack.axis = UILayoutConstraintAxisVertical;
    self.gridStack.spacing = 0;
    self.gridStack.translatesAutoresizingMaskIntoConstraints = NO;
    [panel addSubview:self.gridStack];

    for (NSInteger r = 0; r < 3; r++) {
        if (r > 0) {
            UIView *h = UZHairline();
            [h.heightAnchor constraintEqualToConstant:0.5].active = YES;
            [self.gridStack addArrangedSubview:h];
        }
        NSMutableArray *cells = [NSMutableArray array];
        for (NSInteger c = 0; c < 5; c++) {
            NSInteger idx = r * 5 + c;
            if (c > 0) {
                UIView *hv = UZHairlineV();
                hv.accessibilityIdentifier = @"hair";
                [cells addObject:hv];
            }
            [cells addObject:[self cmdCell:defs[idx] index:idx]];
        }
        UIView *row = [self chain:cells];
        [row.heightAnchor constraintEqualToConstant:64].active = YES;
        [self.gridStack addArrangedSubview:row];
    }
    [NSLayoutConstraint activateConstraints:@[
        [self.gridStack.topAnchor constraintEqualToAnchor:panel.topAnchor],
        [self.gridStack.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor],
        [self.gridStack.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor],
        [self.gridStack.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor]]];
    [self.stack addArrangedSubview:panel];
}

- (UIControl *)cmdCell:(NSArray *)def index:(NSInteger)idx {
    UIControl *c = [UIControl new];
    c.translatesAutoresizingMaskIntoConstraints = NO;
    c.tag = idx;
    UIImageView *ic = UZSymbol(def[0], [UZTheme brand], 18);
    UILabel *l = UZTxt(def[1], 11.5, UIFontWeightMedium, [UZColorToken textSecondary]);
    [c addSubview:ic];
    [c addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [ic.topAnchor constraintEqualToAnchor:c.topAnchor constant:14],
        [ic.centerXAnchor constraintEqualToAnchor:c.centerXAnchor],
        [l.topAnchor constraintEqualToAnchor:ic.bottomAnchor constant:6],
        [l.centerXAnchor constraintEqualToAnchor:c.centerXAnchor]]];
    [c addTarget:self action:@selector(cmdTapped:) forControlEvents:UIControlEventTouchUpInside];
    return c;
}

- (UIView *)chain:(NSArray<UIView *> *)cells {
    UIView *row = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *firstCell = nil, *prev = nil;
    for (UIView *v in cells) {
        BOOL hair = [v.accessibilityIdentifier isEqualToString:@"hair"];
        [row addSubview:v];
        if (prev) [v.leadingAnchor constraintEqualToAnchor:prev.trailingAnchor].active = YES;
        else [v.leadingAnchor constraintEqualToAnchor:row.leadingAnchor].active = YES;
        [v.topAnchor constraintEqualToAnchor:row.topAnchor].active = YES;
        [v.bottomAnchor constraintEqualToAnchor:row.bottomAnchor].active = YES;
        if (hair) [v.widthAnchor constraintEqualToConstant:0.5].active = YES;
        else if (!firstCell) firstCell = v;
        else [v.widthAnchor constraintEqualToAnchor:firstCell.widthAnchor].active = YES;
        prev = v;
    }
    if (prev) [prev.trailingAnchor constraintEqualToAnchor:row.trailingAnchor].active = YES;
    return row;
}

#pragma mark - 下发

- (void)cmdTapped:(UIControl *)c {
    if (self.busy) return;
    NSInteger count = (NSInteger)(sizeof(kCmds) / sizeof(kCmds[0]));
    if (c.tag < 0 || c.tag >= count) return;
    if (![CCControl hasPin]) { [self promptPin]; return; }
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [h impactOccurred];
    NSString *cmd = kCmds[c.tag];
    NSDictionary *air = nil;
    if ([cmd isEqualToString:@"OpenAir"]) {
        air = @{@"temperature": @(self.temp), @"windPower": @(self.wind), @"airModel": @(self.mode)};
    }
    [self run:cmd air:air];
}

- (void)airOn {
    if (self.busy) return;
    if (![CCControl hasPin]) { [self promptPin]; return; }
    [self run:@"OpenAir" air:@{@"temperature": @(self.temp),
                               @"windPower": @(self.wind),
                               @"airModel": @(self.mode)}];
}

- (void)airOff {
    if (self.busy) return;
    if (![CCControl hasPin]) { [self promptPin]; return; }
    [self run:@"CloseAir" air:nil];
}

- (void)run:(NSString *)cmd air:(NSDictionary *)air {
    self.busy = YES;
    [self setResult:[NSString stringWithFormat:@"下发 %@ …", UZCmdName(cmd)]
              color:[UZColorToken textSecondary] dot:[UZTheme brand]];
    __weak typeof(self) w = self;
    [CCControl run:cmd type:cmd air:air completion:^(NSString *m, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            w.busy = NO;
            [w setResult:(m ?: (e ? e.localizedDescription : @"已下发"))
                   color:(e ? [UZColorToken danger] : [UZColorToken ok])
                     dot:(e ? [UZColorToken danger] : [UZColorToken ok])];
            if (!e && [[UZStore shared] respondsToSelector:@selector(refresh)]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ [[UZStore shared] refresh]; });
            }
        });
    }];
}

- (void)promptPin {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"还没设置控车码"
        message:@"控车码在「我的 → 连接与凭据」里设置。" preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"去设置" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [self.navigationController pushViewController:[SettingsVC new] animated:YES];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)selfTestTapped {
    if (self.busy) return;
    self.busy = YES;
    [self setResult:@"自检中（不下发指令）…" color:[UZColorToken textSecondary] dot:[UZTheme brand]];
    __weak typeof(self) w = self;
    [CCControl selfTest:^(NSString *m, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            w.busy = NO;
            [w setResult:(m ?: (e ? e.localizedDescription : @"自检完成"))
                   color:(e ? [UZColorToken danger] : [UZColorToken ok])
                     dot:(e ? [UZColorToken danger] : [UZColorToken ok])];
        });
    }];
}

@end
