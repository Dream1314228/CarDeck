#import "CarViewController.h"
#import "ControlVC.h"
#import "CCAPI.h"
#import "SettingsVC.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

#pragma mark - 主题

static UIColor *kBg, *kCard, *kLine, *kText, *kDim, *kFaint, *kAccent, *kWarn, *kBad, *kBlue;

static UIColor *Hex(NSString *h) {
    unsigned int v = 0;
    [[NSScanner scannerWithString:[h stringByReplacingOccurrencesOfString:@"#" withString:@""]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1];
}

static void CCTextColors(void) {
    kBg = Hex(@"#08090b"); kCard = Hex(@"#13161a"); kLine = Hex(@"#1e232a");
    kText = Hex(@"#f2f4f6"); kDim = Hex(@"#98a1ac"); kFaint = Hex(@"#6f7782");
    kAccent = Hex(@"#3ddc84"); kWarn = Hex(@"#f5b544"); kBad = Hex(@"#ff5f6d"); kBlue = Hex(@"#4aa8ff");
}

/// 取原始值，空值统一成 "—"
static NSString *S(NSDictionary *d, NSString *k) {
    id v = d[k];
    if (!v || v == NSNull.null) return @"—";
    if ([v isKindOfClass:NSString.class]) return [(NSString *)v length] ? v : @"—";
    if ([v isKindOfClass:NSNumber.class]) {
        double dv = [v doubleValue];
        if (dv == (long long)dv) return [NSString stringWithFormat:@"%lld", (long long)dv];
        return [NSString stringWithFormat:@"%.1f", dv];
    }
    return @"—";
}

static NSString *SU(NSDictionary *d, NSString *k, NSString *unit) {
    NSString *s = S(d, k);
    return [s isEqualToString:@"—"] ? s : [s stringByAppendingString:unit];
}

static BOOL Flag(NSDictionary *d, NSString *k) {
    id v = d[k];
    if (!v || v == NSNull.null) return NO;
    if ([v isKindOfClass:NSNumber.class]) return [v boolValue];
    return [S(d, k) isEqualToString:@"1"] || [S(d, k) isEqualToString:@"true"];
}

/// gpsTime 可能是秒/毫秒时间戳，也可能是 "yyyy-MM-dd HH:mm:ss"
static NSString *Clock(id raw) {
    if (!raw || raw == NSNull.null) return @"—";
    NSDate *date = nil;
    if ([raw isKindOfClass:NSNumber.class]) {
        double t = [raw doubleValue];
        if (t > 1e12) t /= 1000.0;
        if (t > 1e9) date = [NSDate dateWithTimeIntervalSince1970:t];
    } else if ([raw isKindOfClass:NSString.class]) {
        NSString *s = raw;
        NSDateFormatter *df = [NSDateFormatter new];
        df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        date = [df dateFromString:s];
        if (!date) {
            df.dateFormat = @"yyyy-MM-dd HH:mm";
            date = [df dateFromString:s];
        }
        if (!date && s.length >= 5) return [s substringFromIndex:s.length - 5];
    }
    if (!date) return @"—";
    NSDateFormatter *out = [NSDateFormatter new];
    out.dateFormat = @"HH:mm";
    return [out stringFromDate:date];
}

#pragma mark - 环形电量

@interface GaugeView : UIView
@property (nonatomic, strong) CAShapeLayer *track;
@property (nonatomic, strong) CAShapeLayer *arc;
@property (nonatomic, strong) UILabel *num;
@property (nonatomic, strong) UILabel *cap;
@property (nonatomic) CGFloat lastPct;
@end

@implementation GaugeView

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.track = [CAShapeLayer layer];
        self.track.fillColor = UIColor.clearColor.CGColor;
        self.track.strokeColor = Hex(@"#1c2128").CGColor;
        self.track.lineWidth = 12;
        self.track.lineCap = kCALineCapRound;
        [self.layer addSublayer:self.track];

        self.arc = [CAShapeLayer layer];
        self.arc.fillColor = UIColor.clearColor.CGColor;
        self.arc.strokeColor = kAccent.CGColor;
        self.arc.lineWidth = 12;
        self.arc.lineCap = kCALineCapRound;
        self.arc.strokeEnd = 0;
        self.arc.shadowColor = kAccent.CGColor;
        self.arc.shadowOpacity = 0.35;
        self.arc.shadowRadius = 7;
        self.arc.shadowOffset = CGSizeZero;
        [self.layer addSublayer:self.arc];

        self.num = [UILabel new];
        self.num.font = [UIFont monospacedDigitSystemFontOfSize:33 weight:UIFontWeightSemibold];
        self.num.textColor = kText;
        self.num.textAlignment = NSTextAlignmentCenter;
        [self addSubview:self.num];

        self.cap = [UILabel new];
        self.cap.text = @"剩余电量";
        self.cap.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        self.cap.textColor = kDim;
        self.cap.textAlignment = NSTextAlignmentCenter;
        [self addSubview:self.cap];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    CGFloat r = (side - 12) / 2.0 - 4;
    UIBezierPath *p = [UIBezierPath bezierPathWithArcCenter:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds))
                                                    radius:r startAngle:-M_PI_2 endAngle:M_PI_2 * 3 clockwise:YES];
    self.track.path = p.CGPath;
    self.arc.path = p.CGPath;
    self.num.frame = CGRectMake(0, CGRectGetMidY(self.bounds) - 34, self.bounds.size.width, 40);
    self.cap.frame = CGRectMake(0, CGRectGetMidY(self.bounds) + 6, self.bounds.size.width, 14);
}

- (void)setPct:(CGFloat)pct tint:(UIColor *)tint animated:(BOOL)animated {
    CGFloat p = MAX(0, MIN(1, pct / 100.0));
    self.lastPct = p;
    self.arc.strokeColor = tint.CGColor;
    self.arc.shadowColor = tint.CGColor;
    self.num.text = [NSString stringWithFormat:@"%.0f%%", pct];

    if (animated) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        a.fromValue = @(0);
        a.toValue = @(p);
        a.duration = 0.9;
        a.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0.8 :0.2 :1];
        [self.arc addAnimation:a forKey:@"grow"];
        [UIView transitionWithView:self.num duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{
            self.num.textColor = tint;
        } completion:nil];
    } else {
        self.num.textColor = tint;
    }
    self.arc.strokeEnd = p;
}

@end

#pragma mark - 主界面

@interface CarViewController () <UIScrollViewDelegate>
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) UIRefreshControl *refresher;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) NSDictionary *raw;
@property (nonatomic, strong) NSDictionary *locData;
@property (nonatomic) BOOL online;
@property (nonatomic) BOOL loading;
@property (nonatomic) BOOL didRetry;
@property (nonatomic) NSInteger seq;
@property (nonatomic, copy) NSString *errMsg;
@property (nonatomic, strong) NSDate *updatedAt;
@property (nonatomic, strong) NSTimer *timer;
@end

@implementation CarViewController {
    BOOL _didAnimate;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CCTextColors();

    self.view.backgroundColor = kBg;
    self.title = @"车况";

    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = kBg;
    ap.shadowColor = UIColor.clearColor;
    ap.titleTextAttributes = @{NSForegroundColorAttributeName: kText,
                               NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]};
    self.navigationController.navigationBar.standardAppearance = ap;
    self.navigationController.navigationBar.scrollEdgeAppearance = ap;
    self.navigationController.navigationBar.tintColor = kAccent;

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"控车" style:UIBarButtonItemStylePlain target:self action:@selector(openControl)],
        [[UIBarButtonItem alloc] initWithTitle:@"设置" style:UIBarButtonItemStylePlain target:self action:@selector(openSettings)]];
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = kDim;
    self.spinner.hidesWhenStopped = YES;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:self.spinner];

    self.scroll = [UIScrollView new];
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.scroll.alwaysBounceVertical = YES;
    self.scroll.delegate = self;
    self.scroll.contentInset = UIEdgeInsetsMake(4, 0, 30, 0);
    [self.view addSubview:self.scroll];
    [NSLayoutConstraint activateConstraints:@[
        [self.scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    self.stack = [UIStackView new];
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 14;
    [self.scroll addSubview:self.stack];
    UILayoutGuide *cg = self.scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.stack.topAnchor constraintEqualToAnchor:cg.topAnchor constant:8],
        [self.stack.leadingAnchor constraintEqualToAnchor:cg.leadingAnchor constant:18],
        [self.stack.trailingAnchor constraintEqualToAnchor:cg.trailingAnchor constant:-18],
        [self.stack.bottomAnchor constraintEqualToAnchor:cg.bottomAnchor constant:-24],
        [self.stack.widthAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.widthAnchor constant:-36],
    ]];

    self.refresher = [UIRefreshControl new];
    self.refresher.tintColor = kDim;
    [self.refresher addTarget:self action:@selector(pullRefresh) forControlEvents:UIControlEventValueChanged];
    [self.scroll addSubview:self.refresher];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(becameActive)
                                                 name:UIApplicationDidBecomeActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(resignActive)
                                                 name:UIApplicationDidEnterBackgroundNotification object:nil];

    [self load];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self startTimer];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.timer invalidate];
    self.timer = nil;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self.timer invalidate];
}

#pragma mark - 刷新节奏

- (void)startTimer {
    [self.timer invalidate];
    // 前台每 60 秒静默拉一次，下拉手势随时可手动刷
    self.timer = [NSTimer scheduledTimerWithTimeInterval:60 target:self selector:@selector(autoRefresh) userInfo:nil repeats:YES];
    self.timer.tolerance = 10;
}

- (void)becameActive {
    [self startTimer];
    if (self.updatedAt && -[self.updatedAt timeIntervalSinceNow] > 120) [self fetchQuietly];
}

- (void)resignActive {
    [self.timer invalidate];
    self.timer = nil;
}

- (void)autoRefresh { [self fetchQuietly]; }

- (void)pullRefresh {
    if (self.loading) { [self.refresher endRefreshing]; return; }
    [self load];
}

#pragma mark - 拉数据

- (void)load {
    self.loading = YES;
    self.didRetry = NO;
    [self.spinner startAnimating];
    [self render];
    __weak typeof(self) w = self;
    [CCAPI ensureToken:^(NSString *token, NSError *e) {
        CarViewController *s = w;
        if (!s) return;
        if (e) {
            s.loading = NO;
            [s.refresher endRefreshing];
            [s.spinner stopAnimating];
            s.errMsg = e.localizedDescription;
            [s render];
            return;
        }
        [s fetch];
    }];
}

- (void)fetchQuietly {
    if (self.loading) return;
    self.loading = YES;
    [self.spinner startAnimating];
    [self fetch];
}

- (void)fetch {
    NSInteger my = ++self.seq;
    __weak typeof(self) w = self;
    [CCAPI fetchWithToken:[CCAPI accessToken] car:[CCAPI carId]
               completion:^(NSDictionary *data, NSDictionary *loc, BOOL online, NSError *e) {
        CarViewController *s = w;
        if (!s || my != s.seq) return;
        if (e) {
            if (!s.didRetry) {
                s.didRetry = YES;
                [s refreshThenFetch];
                return;
            }
            s.loading = NO;
            [s.refresher endRefreshing];
            [s.spinner stopAnimating];
            s.errMsg = e.localizedDescription;
            [s render];
            return;
        }
        s.didRetry = NO;
        s.loading = NO;
        s.errMsg = nil;
        s.raw = data;
        s.locData = loc;
        s.online = online;
        s.updatedAt = [NSDate date];
        [s.refresher endRefreshing];
        [s.spinner stopAnimating];
        [s render];
    }];
}

- (void)refreshThenFetch {
    __weak typeof(self) w = self;
    [CCAPI refreshNow:^(NSString *token, NSError *e) {
        CarViewController *s = w;
        if (!s) return;
        if (token.length) { [s fetch]; return; }
        s.loading = NO;
        [s.refresher endRefreshing];
        [s.spinner stopAnimating];
        s.errMsg = [NSString stringWithFormat:@"续期失败：%@", e.localizedDescription ?: @"未知"];
        [s render];
    }];
}

- (void)openControl {
    [self.navigationController pushViewController:[ControlVC new] animated:YES];
}

- (void)openSettings {
    SettingsVC *vc = [SettingsVC new];
    __weak typeof(self) w = self;
    vc.onChange = ^{
        CarViewController *s = w;
        if (s) [s load];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

#pragma mark - 视图零件

- (UILabel *)label:(NSString *)t size:(CGFloat)s weight:(UIFontWeight)w color:(UIColor *)c {
    UILabel *l = [UILabel new];
    l.text = t;
    l.font = [UIFont systemFontOfSize:s weight:w];
    l.textColor = c;
    l.numberOfLines = 0;
    return l;
}

- (UILabel *)mono:(NSString *)t size:(CGFloat)s weight:(UIFontWeight)w color:(UIColor *)c {
    UILabel *l = [UILabel new];
    l.text = t;
    l.font = [UIFont monospacedDigitSystemFontOfSize:s weight:w];
    l.textColor = c;
    l.numberOfLines = 1;
    return l;
}

- (UIView *)card:(UIView *)content pad:(CGFloat)pad {
    UIView *box = [UIView new];
    box.backgroundColor = kCard;
    box.layer.cornerRadius = 20;
    box.layer.borderWidth = 1;
    box.layer.borderColor = kLine.CGColor;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:box.topAnchor constant:pad],
        [content.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:pad],
        [content.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-pad],
        [content.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-pad],
    ]];
    return box;
}

- (UIView *)sectionTitle:(NSString *)t {
    UILabel *l = [self label:t size:12 weight:UIFontWeightSemibold color:kFaint];
    l.attributedText = [[NSAttributedString alloc] initWithString:t attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold],
        NSForegroundColorAttributeName: kFaint,
        NSKernAttributeName: @0.8}];
    UIView *wrap = [UIView new];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:4],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
    ]];
    return wrap;
}

- (UIView *)kvRow:(NSString *)k v:(NSString *)v strong:(BOOL)strong {
    UIStackView *r = [UIStackView new];
    r.axis = UILayoutConstraintAxisHorizontal;
    r.alignment = UIStackViewAlignmentFirstBaseline;
    UILabel *a = [self label:k size:14 weight:UIFontWeightRegular color:kDim];
    UILabel *b = [self mono:v size:14 weight:strong ? UIFontWeightSemibold : UIFontWeightMedium color:kText];
    b.textAlignment = NSTextAlignmentRight;
    UIView *gap = [UIView new];
    [gap setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [gap setContentCompressionResistancePriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [r addArrangedSubview:a];
    [r addArrangedSubview:gap];
    [r addArrangedSubview:b];
    [b setContentHuggingPriority:751 forAxis:UILayoutConstraintAxisHorizontal];
    [b setContentCompressionResistancePriority:751 forAxis:UILayoutConstraintAxisHorizontal];
    return r;
}

- (UIView *)statusTile:(NSString *)title value:(NSString *)v hot:(BOOL)hot on:(BOOL)on {
    UILabel *t = [self label:title size:11 weight:UIFontWeightMedium color:kFaint];
    UILabel *val = [self label:v size:13 weight:UIFontWeightSemibold
                          color:hot ? kBad : (on ? kAccent : kText)];
    UIStackView *inner = [UIStackView new];
    inner.axis = UILayoutConstraintAxisVertical;
    inner.spacing = 3;
    [inner addArrangedSubview:t];
    [inner addArrangedSubview:val];
    UIView *box = [UIView new];
    box.backgroundColor = Hex(@"#191d23");
    box.layer.cornerRadius = 14;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
        [inner.topAnchor constraintEqualToAnchor:box.topAnchor constant:11],
        [inner.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-11],
        [inner.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:12],
        [inner.trailingAnchor constraintLessThanOrEqualToAnchor:box.trailingAnchor constant:-8],
    ]];
    return box;
}

- (void)animateIn:(NSArray<UIView *> *)views {
    [views enumerateObjectsUsingBlock:^(UIView *v, NSUInteger i, BOOL *stop) {
        v.alpha = 0;
        v.transform = CGAffineTransformMakeTranslation(0, 10);
        [UIView animateWithDuration:0.42 delay:0.04 * i
             usingSpringWithDamping:0.9 initialSpringVelocity:0.2
                            options:UIViewAnimationOptionAllowUserInteraction animations:^{
            v.alpha = 1;
            v.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
}

#pragma mark - 渲染

- (NSString *)chargeText:(NSDictionary *)d {
    id raw = d[@"chargeStatus"];
    if (!raw || raw == NSNull.null) return @"—";
    switch ([raw intValue]) {
        case 1: return @"充电中";
        case 4: return @"放电中";
        case 0:
        case 3: return @"未充电";        // 3 实测出现在停车、枪未插时
        default: return @"—";            // 2 等语义没验证过，宁可不写
    }
}

- (void)render {
    for (UIView *v in self.stack.arrangedSubviews) {
        [self.stack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    NSMutableArray<UIView *> *anim = [NSMutableArray array];

    if (!self.raw.count) {
        UIView *box;
        if (self.errMsg) {
            UIStackView *e = [UIStackView new];
            e.axis = UILayoutConstraintAxisVertical;
            e.spacing = 10;
            [e addArrangedSubview:[self label:@"没拿到车况" size:16 weight:UIFontWeightSemibold color:kText]];
            [e addArrangedSubview:[self label:self.errMsg size:13 weight:UIFontWeightRegular color:kBad]];
            [e addArrangedSubview:[self label:@"下拉重试；持续失败多半是 token 过期，去右上角「设置」续期。" size:13
                                     weight:UIFontWeightRegular color:kDim]];
            UIButton *retry = [UIButton buttonWithType:UIButtonTypeSystem];
            [retry setTitle:@"重试" forState:UIControlStateNormal];
            retry.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
            [retry setTitleColor:Hex(@"#06110a") forState:UIControlStateNormal];
            retry.backgroundColor = kAccent;
            retry.layer.cornerRadius = 12;
            [retry.heightAnchor constraintEqualToConstant:42].active = YES;
            [retry addTarget:self action:@selector(load) forControlEvents:UIControlEventTouchUpInside];
            [e addArrangedSubview:retry];
            box = [self card:e pad:18];
        } else {
            UIStackView *e = [UIStackView new];
            e.axis = UILayoutConstraintAxisHorizontal;
            e.spacing = 10;
            e.alignment = UIStackViewAlignmentCenter;
            UIActivityIndicatorView *sp = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
            sp.color = kDim;
            [sp startAnimating];
            [e addArrangedSubview:sp];
            [e addArrangedSubview:[self label:@"正在连接车辆…" size:14 weight:UIFontWeightRegular color:kDim]];
            box = [self card:e pad:18];
        }
        [self.stack addArrangedSubview:box];
        [self animateIn:@[box]];
        return;
    }

    NSDictionary *d = self.raw;
    NSDictionary *l = self.locData ?: @{};

    // 顶部状态
    UIView *dot = [UIView new];
    dot.backgroundColor = self.online ? kAccent : kFaint;
    dot.layer.cornerRadius = 4;
    dot.translatesAutoresizingMaskIntoConstraints = NO;
    [dot.widthAnchor constraintEqualToConstant:8].active = YES;
    [dot.heightAnchor constraintEqualToConstant:8].active = YES;
    if (self.online) {
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
        pulse.fromValue = @1; pulse.toValue = @0.35;
        pulse.duration = 1.4; pulse.autoreverses = YES; pulse.repeatCount = HUGE_VALF;
        [dot.layer addAnimation:pulse forKey:@"pulse"];
    }
    UILabel *st = [self label:self.online ? @"车辆在线" : @"车辆离线" size:15 weight:UIFontWeightSemibold color:kText];
    UIView *sp = [UIView new];
    [sp setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    NSDateFormatter *hf = [NSDateFormatter new];
    hf.dateFormat = @"HH:mm";
    NSString *stamp = self.updatedAt ? [NSString stringWithFormat:@"更新 %@", [hf stringFromDate:self.updatedAt]] : @"";
    UILabel *tm = [self mono:stamp size:12 weight:UIFontWeightRegular color:kFaint];
    UIStackView *head = [UIStackView new];
    head.axis = UILayoutConstraintAxisHorizontal;
    head.alignment = UIStackViewAlignmentCenter;
    [head addArrangedSubview:dot];
    [head addArrangedSubview:st];
    [head addArrangedSubview:sp];
    [head addArrangedSubview:tm];
    [head setCustomSpacing:8 afterView:dot];
    [self.stack addArrangedSubview:head];
    [anim addObject:head];

    // 电量 + 续航
    double soc = [d[@"socDsp"] doubleValue];
    if (soc <= 0 && d[@"soc"]) soc = [d[@"soc"] doubleValue];
    UIColor *tint = soc >= 50 ? kAccent : (soc >= 20 ? kWarn : kBad);
    GaugeView *g = [[GaugeView alloc] initWithFrame:CGRectMake(0, 0, 136, 136)];
    [g.widthAnchor constraintEqualToConstant:136].active = YES;
    [g.heightAnchor constraintEqualToConstant:136].active = YES;
    [g setPct:soc tint:tint animated:YES];

    UIStackView *rights = [UIStackView new];
    rights.axis = UILayoutConstraintAxisVertical;
    rights.spacing = 11;
    rights.distribution = UIStackViewDistributionFillEqually;
    [rights addArrangedSubview:[self kvRow:@"纯电续航" v:SU(d, @"remainedPowerMile", @" km") strong:YES]];
    [rights addArrangedSubview:[self kvRow:@"燃油续航" v:SU(d, @"remainedOilMile", @" km") strong:NO]];
    [rights addArrangedSubview:[self kvRow:@"总里程" v:SU(d, @"totalOdometer", @" km") strong:NO]];
    [rights addArrangedSubview:[self kvRow:@"12V 电池" v:SU(d, @"batteryVoltage", @" V") strong:NO]];

    UIStackView *hero = [UIStackView new];
    hero.axis = UILayoutConstraintAxisHorizontal;
    hero.spacing = 16;
    hero.alignment = UIStackViewAlignmentCenter;
    [hero addArrangedSubview:g];
    [hero addArrangedSubview:rights];
    UIView *heroCard = [self card:hero pad:18];
    [self.stack addArrangedSubview:heroCard];
    [anim addObject:heroCard];

    // 状态四联
    BOOL doorOpen = Flag(d, @"driverDoor") || Flag(d, @"rightFrontDoor")
                 || Flag(d, @"leftRearDoor") || Flag(d, @"rightRearDoor");
    BOOL winOpen = [d[@"leftAnteriorWindowDegree"] doubleValue] > 0 || [d[@"rightAnteriorWindowDegree"] doubleValue] > 0
                || [d[@"leftRearWindowDegree"] doubleValue] > 0 || [d[@"rightRearWindowDegree"] doubleValue] > 0;
    BOOL acOn = Flag(d, @"airSystemStatus");
    NSString *charge = [self chargeText:d];

    UIStackView *tiles = [UIStackView new];
    tiles.axis = UILayoutConstraintAxisHorizontal;
    tiles.spacing = 8;
    tiles.distribution = UIStackViewDistributionFillEqually;
    [tiles addArrangedSubview:[self statusTile:@"车门" value:doorOpen ? @"未关" : @"已关" hot:doorOpen on:!doorOpen]];
    [tiles addArrangedSubview:[self statusTile:@"车窗" value:winOpen ? @"未关" : @"已关" hot:winOpen on:!winOpen]];
    [tiles addArrangedSubview:[self statusTile:@"空调" value:acOn ? @"开" : @"关" hot:NO on:acOn]];
    [tiles addArrangedSubview:[self statusTile:@"充电" value:charge hot:NO on:[charge isEqualToString:@"充电中"]]];
    [self.stack addArrangedSubview:tiles];
    [anim addObject:tiles];

    // 门窗
    [self.stack addArrangedSubview:[self sectionTitle:@"门窗"]];
    NSArray *doorNames = @[@"左前", @"右前", @"左后", @"右后"];
    NSArray *doorKeys  = @[@"driverDoor", @"rightFrontDoor", @"leftRearDoor", @"rightRearDoor"];
    NSArray *winKeys   = @[@"leftAnteriorWindowDegree", @"rightAnteriorWindowDegree",
                           @"leftRearWindowDegree", @"rightRearWindowDegree"];
    UIStackView *dw = [UIStackView new];
    dw.axis = UILayoutConstraintAxisVertical;
    dw.spacing = 12;
    for (int i = 0; i < 4; i++) {
        BOOL open = Flag(d, doorKeys[i]);
        double deg = [d[winKeys[i]] doubleValue];
        NSString *ws = deg > 0 ? [NSString stringWithFormat:@"开 %.0f%%", deg] : @"关";
        NSString *line = [NSString stringWithFormat:@"门%@ · 窗%@", open ? @"开" : @"关", ws];
        [dw addArrangedSubview:[self kvRow:doorNames[i] v:line strong:open]];
    }
    UIView *dwCard = [self card:dw pad:18];
    [self.stack addArrangedSubview:dwCard];
    [anim addObject:dwCard];

    // 胎压
    [self.stack addArrangedSubview:[self sectionTitle:@"胎压"]];
    NSArray *tireKeys = @[@"lfTyrePressure", @"rfTyrePressure", @"lrTyrePressure", @"rrTyrePressure"];
    NSArray *tempKeys = @[@"leftFrontTireTemperature", @"rightFrontTireTemperature",
                          @"leftRearTireTemperature", @"rightRearTireTemperature"];
    UIStackView *grid = [UIStackView new];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 10;
    for (int row = 0; row < 2; row++) {
        UIStackView *line = [UIStackView new];
        line.axis = UILayoutConstraintAxisHorizontal;
        line.spacing = 10;
        line.distribution = UIStackViewDistributionFillEqually;
        for (int col = 0; col < 2; col++) {
            int i = row * 2 + col;
            UIView *cell = [UIView new];
            cell.backgroundColor = Hex(@"#191d23");
            cell.layer.cornerRadius = 14;

            UILabel *name = [UILabel new];
            name.attributedText = [[NSAttributedString alloc] initWithString:doorNames[i] attributes:@{
                NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightMedium],
                NSForegroundColorAttributeName: kFaint, NSKernAttributeName: @0.5}];
            UILabel *temp = [self mono:[NSString stringWithFormat:@"%@°", S(d, tempKeys[i])]
                                  size:11 weight:UIFontWeightRegular color:kFaint];
            UIView *spacer = [UIView new];
            [spacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
            UIStackView *top = [UIStackView new];
            top.axis = UILayoutConstraintAxisHorizontal;
            [top addArrangedSubview:name];
            [top addArrangedSubview:spacer];
            [top addArrangedSubview:temp];

            UILabel *val = [self mono:S(d, tireKeys[i]) size:21 weight:UIFontWeightSemibold color:kText];
            UILabel *unit = [self label:@" kPa" size:11 weight:UIFontWeightRegular color:kFaint];
            UIStackView *vr = [UIStackView new];
            vr.axis = UILayoutConstraintAxisHorizontal;
            vr.alignment = UIStackViewAlignmentLastBaseline;
            [vr addArrangedSubview:val];
            [vr addArrangedSubview:unit];
            [vr addArrangedSubview:[UIView new]];

            UIStackView *in = [UIStackView new];
            in.axis = UILayoutConstraintAxisVertical;
            in.spacing = 5;
            [in addArrangedSubview:top];
            [in addArrangedSubview:vr];
            in.translatesAutoresizingMaskIntoConstraints = NO;
            [cell addSubview:in];
            [NSLayoutConstraint activateConstraints:@[
                [in.topAnchor constraintEqualToAnchor:cell.topAnchor constant:11],
                [in.bottomAnchor constraintEqualToAnchor:cell.bottomAnchor constant:-11],
                [in.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:13],
                [in.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-13],
            ]];
            [line addArrangedSubview:cell];
        }
        [grid addArrangedSubview:line];
    }
    UIView *tireCard = [self card:grid pad:14];
    [self.stack addArrangedSubview:tireCard];
    [anim addObject:tireCard];

    // 电池
    [self.stack addArrangedSubview:[self sectionTitle:@"电池"]];
    double vmax = [d[@"maxVoltageBattery"] doubleValue], vmin = [d[@"minVoltageBattery"] doubleValue];
    NSString *delta = (vmax > 0 && vmin > 0) ? [NSString stringWithFormat:@"%.0f mV", (vmax - vmin) * 1000] : @"—";
    NSString *tempRange = [NSString stringWithFormat:@"%@ ~ %@ °C", S(d, @"minTemperatureValue"), S(d, @"maxTemperatureValue")];
    UIStackView *bat = [UIStackView new];
    bat.axis = UILayoutConstraintAxisVertical;
    bat.spacing = 12;
    [bat addArrangedSubview:[self kvRow:@"动力电池总电压" v:SU(d, @"totalVoltage", @" V") strong:NO]];
    [bat addArrangedSubview:[self kvRow:@"单体压差" v:delta strong:NO]];
    [bat addArrangedSubview:[self kvRow:@"电芯温度" v:tempRange strong:NO]];
    [bat addArrangedSubview:[self kvRow:@"绝缘电阻" v:SU(d, @"insulateResistance", @" kΩ") strong:NO]];
    UIView *batCard = [self card:bat pad:18];
    [self.stack addArrangedSubview:batCard];
    [anim addObject:batCard];

    // 空调
    [self.stack addArrangedSubview:[self sectionTitle:@"空调"]];
    UIStackView *ac = [UIStackView new];
    ac.axis = UILayoutConstraintAxisVertical;
    ac.spacing = 12;
    [ac addArrangedSubview:[self kvRow:@"设定温度" v:SU(d, @"airConditioningSetTemperature", @" °C") strong:NO]];
    [ac addArrangedSubview:[self kvRow:@"座舱温度" v:SU(d, @"vehicleTemperature", @" °C") strong:NO]];
    [ac addArrangedSubview:[self kvRow:@"车外温度" v:SU(d, @"environmentalTemp", @" °C") strong:NO]];
    UIView *acCard = [self card:ac pad:18];
    [self.stack addArrangedSubview:acCard];
    [anim addObject:acCard];

    // 位置
    if (l.count) {
        [self.stack addArrangedSubview:[self sectionTitle:@"位置"]];
        NSString *city = S(l, @"city"), *addr = S(l, @"address");
        NSString *line1 = [city isEqualToString:@"—"] ? addr : [NSString stringWithFormat:@"%@ %@", city, addr];
        UILabel *a1 = [self label:line1 size:15 weight:UIFontWeightMedium color:kText];
        NSString *spd = SU(l, @"speed", @" km/h");
        NSString *line2 = [NSString stringWithFormat:@"%@ · 定位 %@", spd, Clock(l[@"gpsTime"])];
        UILabel *a2 = [self label:line2 size:12 weight:UIFontWeightRegular color:kDim];
        UIStackView *lb = [UIStackView new];
        lb.axis = UILayoutConstraintAxisVertical;
        lb.spacing = 6;
        [lb addArrangedSubview:a1];
        [lb addArrangedSubview:a2];
        UIView *locCard = [self card:lb pad:18];
        locCard.userInteractionEnabled = YES;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openMaps)];
        [locCard addGestureRecognizer:tap];
        [self.stack addArrangedSubview:locCard];
        [anim addObject:locCard];
    }

    UILabel *foot = [self label:@"只读接口 · 仅本机使用" size:11 weight:UIFontWeightRegular color:kFaint];
    foot.textAlignment = NSTextAlignmentCenter;
    [self.stack addArrangedSubview:foot];

    if (!_didAnimate) {
        [self animateIn:anim];
        _didAnimate = YES;
    }
}

- (void)openMaps {
    NSDictionary *l = self.locData;
    NSString *lat = S(l, @"lat"), *lng = S(l, @"lng");
    if ([lat isEqualToString:@"—"] || [lng isEqualToString:@"—"]) return;
    NSString *u = [NSString stringWithFormat:@"http://maps.apple.com/?ll=%@,%@&q=车辆位置", lat, lng];
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:u] options:@{} completionHandler:nil];
}

@end
