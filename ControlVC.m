#import "ControlVC.h"
#import "CCControl.h"
#import "CCAPI.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "SettingsVC.h"
#import "UZStore.h"
#import "CCTile.h"

#pragma mark - 页面

@interface ControlVC ()
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic, strong) NSMutableArray<CCTile *> *tiles;
@property (nonatomic) NSInteger temp, wind, mode;
@property (nonatomic, strong) UILabel *tempValue, *windValue, *modeValue;
@end

@implementation ControlVC

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"控车"
                                                        image:[UIImage systemImageNamed:@"car"]
                                                selectedImage:[UIImage systemImageNamed:@"car.fill"]];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tiles = [NSMutableArray array];
    self.temp = 24; self.wind = 3; self.mode = 0;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuild)
                                                 name:UZStoreDidUpdateNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tiles removeAllObjects];
    [self rebuild];
}

- (void)rebuild {
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];
    [self.tiles removeAllObjects];
    [self addHeader:@"控车" subtitle:nil];
    [self statusCard];
    [self addGroupTitle:@"车门" topGap:10];
    [self.stack addArrangedSubview:[self rowOf:@[
        [self tile:@"锁车" symbol:@"lock.fill" cmd:@"LockDoor"],
        [self tile:@"解锁" symbol:@"lock.open.fill" cmd:@"UnLockDoor"]]]];

    [self addGroupTitle:@"车窗" topGap:8];
    [self.stack addArrangedSubview:[self rowOf:@[
        [self tile:@"开窗" symbol:@"arrow.up.square" cmd:@"OpenWindow"],
        [self tile:@"关窗" symbol:@"arrow.down.square" cmd:@"CloseWindow"]]]];
    [self.stack addArrangedSubview:[self rowOf:@[
        [self tile:@"留缝" symbol:@"rectangle.compress.vertical" cmd:@"WindowSlit"]]]];

    [self addGroupTitle:@"空调" topGap:8];
    [self airCard];

    [self addGroupTitle:@"灯光与其他" topGap:8];
    [self.stack addArrangedSubview:[self rowOf:@[
        [self tile:@"闪灯" symbol:@"lightbulb.fill" cmd:@"FlashLight"],
        [self tile:@"鸣笛" symbol:@"speaker.wave.2.fill" cmd:@"Whistle"]]]];
    [self.stack addArrangedSubview:[self rowOf:@[
        [self tile:@"寻车" symbol:@"location.fill" cmd:@"RemoteSearchCar"],
        [self tile:@"开天窗" symbol:@"sun.max" cmd:@"SkyWindowLiftUp"]]]];
    [self.stack addArrangedSubview:[self rowOf:@[
        [self tile:@"关天窗" symbol:@"sun.min" cmd:@"CloseDormer"],
        [self tile:@"天窗上翘" symbol:@"arrow.up.to.line" cmd:@"SkyWindowLiftUp"]]]];
    [self.stack addArrangedSubview:[self rowOf:@[
        [self tile:@"开尾门" symbol:@"bag" cmd:@"OpenTrunk"],
        [self tile:@"关尾门" symbol:@"bag.badge.minus" cmd:@"CloseTrunk"]]]];

    [self setBusy:NO];
}

- (UIView *)tile:(NSString *)title symbol:(NSString *)sym cmd:(NSString *)cmd {
    CCTile *t = [CCTile title:title symbol:sym cmd:cmd];
    [t addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.tiles addObject:t];
    return t;
}

#pragma mark - 状态条

- (void)statusCard {
    UIView *card = UZGlass();
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;

    self.spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spin.hidesWhenStopped = YES;
    self.spin.color = [UZColorToken brandDeep];
    self.status = UZLabel(@"就绪", [UIFont systemFontOfSize:13 weight:UIFontWeightMedium], [UZColorToken textSecondary]);
    self.status.numberOfLines = 2;

    UIButton *test = [UIButton buttonWithType:UIButtonTypeSystem];
    [test setTitle:@"自检" forState:UIControlStateNormal];
    test.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    [test setTitleColor:[UZColorToken brandDeep] forState:UIControlStateNormal];
    [test addTarget:self action:@selector(selfTestTapped) forControlEvents:UIControlEventTouchUpInside];

    UIView *sp = [UIView new];
    [sp setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [row addArrangedSubview:self.spin];
    [row addArrangedSubview:self.status];
    [row addArrangedSubview:sp];
    [row addArrangedSubview:test];
    [card.heightAnchor constraintEqualToConstant:56].active = YES;
    UZPin(row, card, 14);
    [self.stack addArrangedSubview:card];
}

#pragma mark - 空调

- (void)airCard {
    UIView *card = UZGlass();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 10;
    col.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *grid = [UIStackView new];
    grid.axis = UILayoutConstraintAxisHorizontal;
    grid.spacing = 8;
    grid.distribution = UIStackViewDistributionFillEqually;
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    self.tempValue = [self stepper:@"温度" value:24 unit:@"°C" minus:@selector(tempMinus) plus:@selector(tempPlus) into:grid];
    self.windValue = [self stepper:@"风量" value:3 unit:@"档" minus:@selector(windMinus) plus:@selector(windPlus) into:grid];
    self.modeValue = [self stepper:@"模式" value:0 unit:@"" minus:@selector(modeMinus) plus:@selector(modePlus) into:grid];
    [col addArrangedSubview:grid];

    CCTile *on = [CCTile title:@"开空调" symbol:@"snowflake" cmd:@"OpenAir"];
    [on addTarget:self action:@selector(airOnTapped) forControlEvents:UIControlEventTouchUpInside];
    CCTile *off = [CCTile title:@"关空调" symbol:@"power" cmd:@"CloseAir"];
    [off addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.tiles addObject:on];
    [self.tiles addObject:off];
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.distribution = UIStackViewDistributionFillEqually;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row addArrangedSubview:on];
    [row addArrangedSubview:off];
    [col addArrangedSubview:row];

    [card.heightAnchor constraintEqualToConstant:152].active = YES;
    UZPin(col, card, 12);
    [self.stack addArrangedSubview:card];
}

- (UILabel *)stepper:(NSString *)title value:(NSInteger)v unit:(NSString *)unit
               minus:(SEL)minus plus:(SEL)plus into:(UIStackView *)row {
    UIView *box = [UIView new];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = [UIColor colorWithWhite:1 alpha:0.5];
    box.layer.cornerRadius = 12;

    UILabel *t = UZLabel(title, [UIFont systemFontOfSize:10.5], [UZColorToken textTertiary]);
    UILabel *val = UZLabel([NSString stringWithFormat:@"%ld%@", (long)v, unit],
                           [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightSemibold],
                           [UZColorToken textPrimary]);
    val.textAlignment = NSTextAlignmentCenter;
    val.numberOfLines = 1;

    UIButton *(^mk)(NSString *) = ^UIButton *(NSString *sym) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b setImage:[UIImage systemImageNamed:sym] forState:UIControlStateNormal];
        b.tintColor = [UZColorToken brandDeep];
        [b.widthAnchor constraintEqualToConstant:24].active = YES;
        [b.heightAnchor constraintEqualToConstant:24].active = YES;
        return b;
    };
    UIButton *m = mk(@"minus.circle.fill"), *p = mk(@"plus.circle.fill");
    [m addTarget:self action:minus forControlEvents:UIControlEventTouchUpInside];
    [p addTarget:self action:plus forControlEvents:UIControlEventTouchUpInside];

    UIStackView *rowBtns = [UIStackView new];
    rowBtns.axis = UILayoutConstraintAxisHorizontal;
    rowBtns.distribution = UIStackViewDistributionEqualCentering;
    rowBtns.translatesAutoresizingMaskIntoConstraints = NO;
    [rowBtns addArrangedSubview:m];
    [rowBtns addArrangedSubview:val];
    [rowBtns addArrangedSubview:p];

    UIStackView *inner = [UIStackView new];
    inner.axis = UILayoutConstraintAxisVertical;
    inner.spacing = 2;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [inner addArrangedSubview:t];
    [inner addArrangedSubview:rowBtns];
    [box addSubview:inner];
    UZPin(inner, box, 8);
    [row addArrangedSubview:box];
    return val;
}

#pragma mark - 交互

- (void)setBusy:(BOOL)busy {
    for (CCTile *t in self.tiles) t.enabled = !busy;
    if (busy) [self.spin startAnimating]; else [self.spin stopAnimating];
}

- (void)flash:(NSString *)text error:(BOOL)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.status.text = text;
        self.status.textColor = error ? [UZColorToken danger] : [UZColorToken textSecondary];
    });
}

- (void)tapped:(CCTile *)t {
    if (![CCControl hasPin]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"还没设置控车码"
            message:@"控车码在「我的 → 连接与凭据」里设置。" preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"去设置" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *x) { [self.navigationController pushViewController:[SettingsVC new] animated:YES]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    [self run:t.cmd];
}

- (void)airOnTapped {
    if (![CCControl hasPin]) { [self tapped:nil]; return; }
    [self runAir];
}

- (void)run:(NSString *)cmd {
    [self setBusy:YES];
    [self flash:[NSString stringWithFormat:@"下发 %@ …", cmd] error:NO];
    __weak typeof(self) w = self;
    [CCControl run:cmd type:cmd air:nil completion:^(NSString *m, NSError *e) {
        [w setBusy:NO];
        [w flash:(m ?: (e ? e.localizedDescription : @"已下发")) error:(e != nil)];
    }];
}

- (void)runAir {
    [self setBusy:YES];
    [self flash:@"下发 OpenAir …" error:NO];
    __weak typeof(self) w = self;
    [CCControl run:@"OpenAir" type:@"OpenAir"
               air:@{@"temperature": @(self.temp), @"windPower": @(self.wind), @"airModel": @(self.mode)}
        completion:^(NSString *m, NSError *e) {
        [w setBusy:NO];
        [w flash:(m ?: (e ? e.localizedDescription : @"已下发")) error:(e != nil)];
    }];
}

- (void)selfTestTapped {
    [self setBusy:YES];
    [self flash:@"自检中（不下发指令）…" error:NO];
    __weak typeof(self) w = self;
    [CCControl selfTest:^(NSString *m, NSError *e) {
        [w setBusy:NO];
        [w flash:(m ?: e.localizedDescription) error:(e != nil)];
    }];
}

- (void)tempMinus { self.temp = MAX(16, self.temp - 1); [self syncAir]; }
- (void)tempPlus  { self.temp = MIN(32, self.temp + 1); [self syncAir]; }
- (void)windMinus { self.wind = MAX(1, self.wind - 1); [self syncAir]; }
- (void)windPlus  { self.wind = MIN(7, self.wind + 1); [self syncAir]; }
- (void)modeMinus { self.mode = MAX(0, self.mode - 1); [self syncAir]; }
- (void)modePlus  { self.mode = MIN(2, self.mode + 1); [self syncAir]; }

- (void)syncAir {
    self.tempValue.text = [NSString stringWithFormat:@"%ld°C", (long)self.temp];
    self.windValue.text = [NSString stringWithFormat:@"%ld档", (long)self.wind];
    self.modeValue.text = [NSString stringWithFormat:@"%ld", (long)self.mode];
}

@end
