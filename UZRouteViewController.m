#import "UZRouteViewController.h"
#import <MapKit/MapKit.h>
#import "CCAPI.h"
#import "UZDesignTokens.h"

@interface UZPlaybackDot : NSObject <MKAnnotation>
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, copy) NSString *title;
@end
@implementation UZPlaybackDot
@end

@interface UZRouteViewController () <MKMapViewDelegate>
@property (nonatomic, copy) NSString *tripId;
@property (nonatomic, copy) NSString *tripTitle;
@property (nonatomic, strong) MKMapView *map;
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UILabel *routeLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spin;

@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UISlider *scrubber;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *totalLabel;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *followButton;
@property (nonatomic, strong) NSMutableArray<UIButton *> *speedButtons;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) MKPolyline *progressLine;
@property (nonatomic, strong) UZPlaybackDot *dot;

@property (nonatomic, strong) NSArray<CLLocation *> *locs;
@property (nonatomic, strong) NSArray<NSNumber *> *times;
@property (nonatomic, assign) double realDuration;
@property (nonatomic, assign) double playDuration;
@property (nonatomic, assign) double progress;
@property (nonatomic, assign) double speed;
@property (nonatomic, assign) BOOL playing;
@property (nonatomic, assign) BOOL follow;
@property (nonatomic, assign) BOOL hasZoomed;
@property (nonatomic, assign) BOOL gestureHooked;
@property (nonatomic, assign) BOOL wasPlayingBeforeScrub;
@property (nonatomic, assign) NSTimeInterval lastTick;
@property (nonatomic, assign) NSTimeInterval lastLineUpdate;
@end

@implementation UZRouteViewController

- (instancetype)initWithTripId:(NSString *)tripId title:(NSString *)title {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _tripId = [tripId copy] ?: @"";
        _tripTitle = [title copy] ?: @"行程轨迹";
        _speed = 1.0;
        _follow = YES;
        _speedButtons = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UZColorToken background];
    UIColor *card = [UZColorToken surface];
    UIColor *text = [UZColorToken textPrimary];
    UIColor *dim = [UZColorToken textSecondary];

    UIView *head = [UIView new];
    head.backgroundColor = card;
    head.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:head];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = text;
    close.backgroundColor = [UZColorToken background];
    close.layer.cornerRadius = 15;
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [head addSubview:close];

    UILabel *kicker = [UILabel new];
    kicker.text = @"TRIP TRACE";
    kicker.font = [UIFont monospacedSystemFontOfSize:8 weight:UIFontWeightMedium];
    kicker.textColor = [UZColorToken brand];
    kicker.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:kicker];

    UILabel *title = [UILabel new];
    title.text = @"行程轨迹";
    title.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    title.textColor = text;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:title];

    self.routeLabel = [UILabel new];
    self.routeLabel.text = self.tripTitle;
    self.routeLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.routeLabel.textColor = dim;
    self.routeLabel.numberOfLines = 2;
    self.routeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:self.routeLabel];

    self.metaLabel = [UILabel new];
    self.metaLabel.text = @"正在读取官方轨迹…";
    self.metaLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.metaLabel.textColor = dim;
    self.metaLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:self.metaLabel];

    self.map = [MKMapView new];
    self.map.delegate = self;
    self.map.mapType = MKMapTypeStandard;
    self.map.showsCompass = YES;
    self.map.showsScale = NO;
    self.map.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.map];

    self.status = [UILabel new];
    self.status.text = @"正在加载轨迹点…";
    self.status.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    self.status.textColor = text;
    self.status.textAlignment = NSTextAlignmentCenter;
    self.status.backgroundColor = [card colorWithAlphaComponent:0.94];
    self.status.layer.cornerRadius = 13;
    self.status.layer.masksToBounds = YES;
    self.status.adjustsFontSizeToFitWidth = YES;
    self.status.minimumScaleFactor = 0.8;
    self.status.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.status];

    self.spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spin.color = [UZColorToken brand];
    self.spin.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.spin];
    [self.spin startAnimating];

    [self buildPanel];

    [NSLayoutConstraint activateConstraints:@[
        [head.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [head.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [head.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [head.bottomAnchor constraintEqualToAnchor:self.routeLabel.bottomAnchor constant:35],

        [close.leadingAnchor constraintEqualToAnchor:head.leadingAnchor constant:16],
        [close.topAnchor constraintEqualToAnchor:head.topAnchor constant:14],
        [close.widthAnchor constraintEqualToConstant:30],
        [close.heightAnchor constraintEqualToConstant:30],

        [kicker.leadingAnchor constraintEqualToAnchor:head.leadingAnchor constant:16],
        [kicker.topAnchor constraintEqualToAnchor:close.bottomAnchor constant:10],

        [title.leadingAnchor constraintEqualToAnchor:kicker.leadingAnchor],
        [title.topAnchor constraintEqualToAnchor:kicker.bottomAnchor constant:4],

        [self.routeLabel.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [self.routeLabel.trailingAnchor constraintEqualToAnchor:head.trailingAnchor constant:-16],
        [self.routeLabel.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:5],

        [self.metaLabel.leadingAnchor constraintEqualToAnchor:self.routeLabel.leadingAnchor],
        [self.metaLabel.trailingAnchor constraintEqualToAnchor:self.routeLabel.trailingAnchor],
        [self.metaLabel.topAnchor constraintEqualToAnchor:self.routeLabel.bottomAnchor constant:6],

        [self.map.topAnchor constraintEqualToAnchor:head.bottomAnchor],
        [self.map.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.map.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.map.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [self.status.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.status.bottomAnchor constraintEqualToAnchor:self.panel.topAnchor constant:-10],
        [self.status.heightAnchor constraintEqualToConstant:30],
        [self.status.widthAnchor constraintGreaterThanOrEqualToConstant:150],
        [self.status.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.status.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-16],

        [self.spin.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spin.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
    ]];

    [self loadDetail];
}

- (void)buildPanel {
    UIColor *card = [UZColorToken surface];
    UIColor *brand = [UZColorToken brand];
    UIColor *dim = [UZColorToken textSecondary];

    self.panel = [UIView new];
    self.panel.backgroundColor = [card colorWithAlphaComponent:0.97];
    self.panel.layer.cornerRadius = 22;
    self.panel.layer.shadowColor = [UIColor blackColor].CGColor;
    self.panel.layer.shadowOpacity = 0.12;
    self.panel.layer.shadowRadius = 18;
    self.panel.layer.shadowOffset = CGSizeMake(0, 8);
    self.panel.alpha = 0;
    self.panel.userInteractionEnabled = NO;
    self.panel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.panel];

    self.elapsedLabel = [UILabel new];
    self.elapsedLabel.text = @"00:00";
    self.elapsedLabel.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.elapsedLabel.textColor = [UZColorToken textPrimary];

    self.totalLabel = [UILabel new];
    self.totalLabel.text = @"00:00";
    self.totalLabel.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.totalLabel.textColor = dim;
    self.totalLabel.textAlignment = NSTextAlignmentRight;

    UIView *timeSpacer = [UIView new];
    [timeSpacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [timeSpacer setContentCompressionResistancePriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *timeRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.elapsedLabel, timeSpacer, self.totalLabel]];
    timeRow.axis = UILayoutConstraintAxisHorizontal;
    timeRow.alignment = UIStackViewAlignmentCenter;
    timeRow.spacing = 8;

    self.scrubber = [UISlider new];
    self.scrubber.minimumValue = 0;
    self.scrubber.maximumValue = 1;
    self.scrubber.value = 0;
    self.scrubber.minimumTrackTintColor = brand;
    self.scrubber.maximumTrackTintColor = [UZColorToken fillMuted];
    self.scrubber.thumbTintColor = brand;
    self.scrubber.continuous = YES;
    [self.scrubber addTarget:self action:@selector(scrubStart:) forControlEvents:UIControlEventTouchDown];
    [self.scrubber addTarget:self action:@selector(scrubChanged:) forControlEvents:UIControlEventValueChanged];
    [self.scrubber addTarget:self action:@selector(scrubEnd:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.playButton.backgroundColor = brand;
    self.playButton.tintColor = [UIColor whiteColor];
    self.playButton.layer.cornerRadius = 22;
    self.playButton.layer.masksToBounds = YES;
    [self.playButton setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    self.playButton.imageView.contentMode = UIViewContentModeScaleAspectFit;
    [self.playButton addTarget:self action:@selector(togglePlay) forControlEvents:UIControlEventTouchUpInside];
    [self.playButton.widthAnchor constraintEqualToConstant:44].active = YES;
    [self.playButton.heightAnchor constraintEqualToConstant:44].active = YES;

    UILabel *caption = [UILabel new];
    caption.text = @"回放";
    caption.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    caption.textColor = dim;
    [caption setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView *speedStack = [[UIStackView alloc] init];
    speedStack.axis = UILayoutConstraintAxisHorizontal;
    speedStack.spacing = 4;
    for (NSNumber *speed in @[@1, @2, @4]) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = speed.integerValue;
        [b setTitle:[NSString stringWithFormat:@"%@×", speed] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightSemibold];
        b.layer.cornerRadius = 8;
        b.layer.masksToBounds = YES;
        [b.widthAnchor constraintEqualToConstant:34].active = YES;
        [b.heightAnchor constraintEqualToConstant:28].active = YES;
        [b addTarget:self action:@selector(speedTapped:) forControlEvents:UIControlEventTouchUpInside];
        [speedStack addArrangedSubview:b];
        [self.speedButtons addObject:b];
    }

    self.followButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.followButton setTitle:@"跟随" forState:UIControlStateNormal];
    [self.followButton setImage:[UIImage systemImageNamed:@"location.fill"] forState:UIControlStateNormal];
    self.followButton.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    self.followButton.layer.cornerRadius = 8;
    self.followButton.layer.masksToBounds = YES;
    self.followButton.contentEdgeInsets = UIEdgeInsetsMake(0, 6, 0, 6);
    [self.followButton.widthAnchor constraintGreaterThanOrEqualToConstant:58].active = YES;
    [self.followButton.heightAnchor constraintEqualToConstant:30].active = YES;
    [self.followButton addTarget:self action:@selector(toggleFollow) forControlEvents:UIControlEventTouchUpInside];

    UIView *controlSpacer = [UIView new];
    [controlSpacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [controlSpacer setContentCompressionResistancePriority:1 forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView *controls = [[UIStackView alloc] initWithArrangedSubviews:@[self.playButton, caption, speedStack, controlSpacer, self.followButton]];
    controls.axis = UILayoutConstraintAxisHorizontal;
    controls.alignment = UIStackViewAlignmentCenter;
    controls.spacing = 8;

    UIStackView *root = [[UIStackView alloc] initWithArrangedSubviews:@[timeRow, self.scrubber, controls]];
    root.axis = UILayoutConstraintAxisVertical;
    root.alignment = UIStackViewAlignmentFill;
    root.spacing = 5;
    root.translatesAutoresizingMaskIntoConstraints = NO;
    [self.panel addSubview:root];

    [NSLayoutConstraint activateConstraints:@[
        [self.panel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.panel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.panel.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10],

        [root.topAnchor constraintEqualToAnchor:self.panel.topAnchor constant:12],
        [root.leadingAnchor constraintEqualToAnchor:self.panel.leadingAnchor constant:14],
        [root.trailingAnchor constraintEqualToAnchor:self.panel.trailingAnchor constant:-14],
        [root.bottomAnchor constraintEqualToAnchor:self.panel.bottomAnchor constant:-12],

        [self.scrubber.heightAnchor constraintEqualToConstant:28],
    ]];

    [self refreshSpeedButtons];
    [self updateFollowButton];
    [self updatePlayButton];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.gestureHooked) return;
    self.gestureHooked = YES;
    for (UIGestureRecognizer *g in self.map.gestureRecognizers) {
        if ([g isKindOfClass:UIPanGestureRecognizer.class] || [g isKindOfClass:UIPinchGestureRecognizer.class]) {
            [g addTarget:self action:@selector(mapGesture:)];
        }
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self pause];
}

- (void)close {
    [self pause];
    if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
    else [self.navigationController popViewControllerAnimated:YES];
}

- (void)loadDetail {
    __weak typeof(self) w = self;
    [CCAPI fetchTripDetail:self.tripId completion:^(NSDictionary *detail, NSError *error) {
        // CCAPI 的 URLSession 回调在后台队列，MKMapView / UILabel 必须回主线程。
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) s = w;
            if (!s) return;
            [s.spin stopAnimating];
            if (error || !detail) {
                s.status.text = error.localizedDescription ?: @"没有拿到轨迹";
                return;
            }
            [s renderDetail:detail];
        });
    }];
}

- (void)renderDetail:(NSDictionary *)detail {
    NSString *start = detail[@"startAddressName"] ?: @"起点";
    NSString *end = detail[@"endAddressName"] ?: @"终点";
    self.routeLabel.text = [NSString stringWithFormat:@"%@ → %@", start, end];

    NSArray *pts = [self pointsFromDetail:detail];
    NSMutableArray<CLLocation *> *locs = [NSMutableArray array];
    NSMutableArray<NSNumber *> *times = [NSMutableArray array];
    double firstMs = 0;
    BOOL timeOK = YES;
    for (NSUInteger i = 0; i < pts.count; i++) {
        NSArray *p = pts[i];
        if (![p isKindOfClass:NSArray.class] || p.count < 2) continue;
        double lng = [p[0] doubleValue], lat = [p[1] doubleValue];
        if (!lng || !lat) continue;
        if (p.count > 5) {
            double ms = [p[5] doubleValue];
            if (ms <= 0) { timeOK = NO; }
            if (firstMs <= 0) firstMs = ms;
            [times addObject:@((ms - firstMs) / 1000.0)];
        } else {
            timeOK = NO;
            [times addObject:@(0)];
        }
        [locs addObject:[[CLLocation alloc] initWithLatitude:lat longitude:lng]];
    }

    NSUInteger n = locs.count;
    if (n < 2) {
        self.status.text = @"这条行程没有足够的轨迹点";
        self.panel.alpha = 0;
        self.panel.userInteractionEnabled = NO;
        return;
    }
    if (!timeOK || times.count != locs.count) {
        NSMutableArray *fallback = [NSMutableArray array];
        for (NSUInteger i = 0; i < n; i++) [fallback addObject:@(i)];
        times = fallback;
    }
    self.locs = locs;
    self.times = times;
    self.realDuration = [times.lastObject doubleValue];
    if (self.realDuration <= 0) {
        NSMutableArray *fallback = [NSMutableArray array];
        for (NSUInteger i = 0; i < n; i++) [fallback addObject:@(i)];
        self.times = fallback;
        self.realDuration = n - 1;
    }
    self.playDuration = MIN(36.0, MAX(14.0, self.realDuration / 12.0));
    if (self.realDuration <= 0) self.playDuration = 18.0;

    double km = [detail[@"mileage"] doubleValue];
    double mins = [detail[@"spendTime"] doubleValue];
    if (mins <= 0) mins = self.realDuration / 60.0;
    double avg = [detail[@"avrgSpeed"] doubleValue];
    if (avg <= 0 && mins > 0) avg = km / (mins / 60.0);
    self.metaLabel.text = [NSString stringWithFormat:@"%.1f km · %.0f 分钟 · %.1f km/h", km, mins, avg];

    CLLocationCoordinate2D *coords = malloc(sizeof(CLLocationCoordinate2D) * n);
    if (!coords) return;
    for (NSUInteger i = 0; i < n; i++) coords[i] = locs[i].coordinate;
    CLLocationCoordinate2D first = coords[0], last = coords[n - 1];
    MKPolyline *route = [MKPolyline polylineWithCoordinates:coords count:n];
    route.title = @"route";
    [self.map addOverlay:route];
    free(coords);

    MKPointAnnotation *a = [MKPointAnnotation new];
    a.coordinate = first;
    a.title = @"起点";
    a.subtitle = start;
    [self.map addAnnotation:a];

    MKPointAnnotation *b = [MKPointAnnotation new];
    b.coordinate = last;
    b.title = @"终点";
    b.subtitle = end;
    [self.map addAnnotation:b];

    self.dot = [UZPlaybackDot new];
    self.dot.coordinate = first;
    self.dot.title = @"车辆";
    [self.map addAnnotation:self.dot];

    [self.map setVisibleMapRect:route.boundingMapRect edgePadding:UIEdgeInsetsMake(60, 40, 160, 40) animated:NO];

    self.progress = 0;
    self.hasZoomed = NO;
    self.follow = YES;
    self.scrubber.value = 0;
    self.totalLabel.text = [self formatDuration:self.realDuration];
    self.elapsedLabel.text = [self formatDuration:0];
    self.status.text = [NSString stringWithFormat:@"%lu 个轨迹点 · 可回放", (unsigned long)n];
    self.panel.alpha = 1;
    self.panel.userInteractionEnabled = YES;
    [self updateFollowButton];
    [self updatePlayButton];
}

- (void)togglePlay {
    if (self.playing) [self pause];
    else [self play];
}

- (void)play {
    if (self.locs.count < 2) return;
    if (self.progress >= 0.999) self.progress = 0;
    if (!self.hasZoomed) {
        self.hasZoomed = YES;
        [self.map setRegion:MKCoordinateRegionMakeWithDistance(self.dot.coordinate, 900, 900) animated:NO];
    }
    self.playing = YES;
    self.lastTick = 0;
    if (!self.displayLink) {
        self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
        self.displayLink.preferredFramesPerSecond = 60;
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    [self updatePlayButton];
}

- (void)pause {
    self.playing = NO;
    [self.displayLink invalidate];
    self.displayLink = nil;
    [self updatePlayButton];
}

- (void)tick:(CADisplayLink *)link {
    if (!self.playing) return;
    NSTimeInterval now = CACurrentMediaTime();
    if (self.lastTick <= 0) { self.lastTick = now; return; }
    double dt = now - self.lastTick;
    self.lastTick = now;
    if (dt > 0.25) dt = 0.25;
    self.progress += dt / self.playDuration * self.speed;
    if (self.progress >= 1) {
        self.progress = 1;
        [self applyProgress];
        [self pause];
        self.status.text = @"回放结束 · 可拖动时间轴回看";
        [self updatePlayButton];
        return;
    }
    [self applyProgress];
}

- (void)applyProgress {
    if (!self.locs.count) return;
    self.progress = MAX(0, MIN(1, self.progress));
    self.scrubber.value = self.progress;
    NSUInteger idx = 0;
    CLLocationCoordinate2D c = [self coordinateAtProgress:self.progress index:&idx];
    self.dot.coordinate = c;
    self.elapsedLabel.text = [self formatDuration:self.progress * self.realDuration];

    if (self.follow) {
        [self.map setCenterCoordinate:c animated:NO];
    }

    NSTimeInterval now = CACurrentMediaTime();
    if (!self.playing || now - self.lastLineUpdate > 0.12 || self.progress >= 1) {
        self.lastLineUpdate = now;
        [self updateLineForIndex:idx coordinate:c];
    }
}

- (void)updateLineForIndex:(NSUInteger)idx coordinate:(CLLocationCoordinate2D)c {
    if (self.progressLine) {
        [self.map removeOverlay:self.progressLine];
        self.progressLine = nil;
    }
    if (idx < 1) return;
    NSUInteger count = idx + 2;
    CLLocationCoordinate2D *cs = malloc(sizeof(CLLocationCoordinate2D) * count);
    if (!cs) return;
    for (NSUInteger i = 0; i <= idx; i++) cs[i] = self.locs[i].coordinate;
    cs[idx + 1] = c;
    MKPolyline *line = [MKPolyline polylineWithCoordinates:cs count:count];
    line.title = @"progress";
    free(cs);
    self.progressLine = line;
    [self.map addOverlay:line];
}

- (CLLocationCoordinate2D)coordinateAtProgress:(double)p index:(NSUInteger *)outIdx {
    NSUInteger n = self.locs.count;
    if (p <= 0) { if (outIdx) *outIdx = 0; return self.locs[0].coordinate; }
    if (p >= 1) { if (outIdx) *outIdx = n - 1; return self.locs[n - 1].coordinate; }
    double target = p * self.realDuration;
    NSUInteger lo = 0, hi = n - 1;
    while (lo + 1 < hi) {
        NSUInteger mid = (lo + hi) / 2;
        if ([self.times[mid] doubleValue] <= target) lo = mid;
        else hi = mid;
    }
    if (outIdx) *outIdx = lo;
    double t0 = [self.times[lo] doubleValue];
    double t1 = [self.times[lo + 1] doubleValue];
    double f = t1 > t0 ? (target - t0) / (t1 - t0) : 0;
    CLLocationCoordinate2D a = self.locs[lo].coordinate;
    CLLocationCoordinate2D b = self.locs[lo + 1].coordinate;
    return CLLocationCoordinate2DMake(a.latitude + (b.latitude - a.latitude) * f,
                                      a.longitude + (b.longitude - a.longitude) * f);
}

- (void)scrubStart:(UISlider *)s {
    self.wasPlayingBeforeScrub = self.playing;
    if (self.playing) [self pause];
}

- (void)scrubChanged:(UISlider *)s {
    self.progress = s.value;
    [self applyProgress];
}

- (void)scrubEnd:(UISlider *)s {
    self.progress = s.value;
    [self applyProgress];
    if (self.wasPlayingBeforeScrub && self.progress < 0.999) [self play];
    self.wasPlayingBeforeScrub = NO;
}

- (void)speedTapped:(UIButton *)b {
    self.speed = b.tag;
    [self refreshSpeedButtons];
}

- (void)refreshSpeedButtons {
    UIColor *brand = [UZColorToken brand];
    UIColor *dim = [UZColorToken textSecondary];
    for (UIButton *b in self.speedButtons) {
        BOOL on = (b.tag == (NSInteger)self.speed);
        b.backgroundColor = on ? [brand colorWithAlphaComponent:0.14] : [UZColorToken fillMuted];
        [b setTitleColor:on ? brand : dim forState:UIControlStateNormal];
    }
}

- (void)toggleFollow {
    self.follow = !self.follow;
    if (self.follow) [self.map setCenterCoordinate:self.dot.coordinate animated:YES];
    [self updateFollowButton];
}

- (void)updateFollowButton {
    UIColor *brand = [UZColorToken brand];
    self.followButton.backgroundColor = self.follow ? [brand colorWithAlphaComponent:0.14] : [UZColorToken fillMuted];
    [self.followButton setTitleColor:self.follow ? brand : [UZColorToken textSecondary] forState:UIControlStateNormal];
    self.followButton.tintColor = self.follow ? brand : [UZColorToken textSecondary];
    [self.followButton setTitle:self.follow ? @"跟随" : @"自由" forState:UIControlStateNormal];
}

- (void)updatePlayButton {
    NSString *icon = self.playing ? @"pause.fill" : (self.progress >= 0.999 ? @"arrow.counterclockwise" : @"play.fill");
    [self.playButton setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
    self.playButton.accessibilityLabel = self.playing ? @"暂停回放" : @"开始回放";
}

- (void)mapGesture:(UIGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan && self.follow) {
        self.follow = NO;
        [self updateFollowButton];
    }
}

- (NSString *)formatDuration:(double)seconds {
    if (!isfinite(seconds) || seconds < 0) seconds = 0;
    NSInteger total = (NSInteger)llround(seconds);
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (NSArray *)pointsFromDetail:(NSDictionary *)detail {
    id raw = detail[@"addressPoints"];
    if ([raw isKindOfClass:NSArray.class]) return raw;
    if (![raw isKindOfClass:NSString.class] || ![(NSString *)raw length]) return @[];
    NSData *d = [(NSString *)raw dataUsingEncoding:NSUTF8StringEncoding];
    id parsed = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
    return [parsed isKindOfClass:NSArray.class] ? parsed : @[];
}

#pragma mark - MKMapViewDelegate

- (MKOverlayRenderer *)mapView:(MKMapView *)mapView rendererForOverlay:(id<MKOverlay>)overlay {
    if ([overlay isKindOfClass:MKPolyline.class]) {
        MKPolylineRenderer *r = [[MKPolylineRenderer alloc] initWithPolyline:(MKPolyline *)overlay];
        BOOL progress = [overlay.title isEqualToString:@"progress"];
        r.strokeColor = progress ? [UZColorToken brand] : [[UZColorToken brand] colorWithAlphaComponent:0.22];
        r.lineWidth = progress ? 6 : 5;
        r.lineCap = kCGLineCapRound;
        r.lineJoin = kCGLineJoinRound;
        return r;
    }
    return nil;
}

- (MKAnnotationView *)mapView:(MKMapView *)mapView viewForAnnotation:(id<MKAnnotation>)annotation {
    if ([annotation isKindOfClass:MKUserLocation.class]) return nil;
    if ([annotation isKindOfClass:UZPlaybackDot.class]) {
        static NSString *dotID = @"tripPlaybackDot";
        MKAnnotationView *v = [mapView dequeueReusableAnnotationViewWithIdentifier:dotID];
        if (!v) {
            v = [[MKAnnotationView alloc] initWithAnnotation:annotation reuseIdentifier:dotID];
            v.image = [self playbackDotImage];
            v.canShowCallout = NO;
            v.collisionMode = MKAnnotationViewCollisionModeNone;
            v.displayPriority = MKFeatureDisplayPriorityRequired;
        }
        v.annotation = annotation;
        return v;
    }
    static NSString *cid = @"tripDot";
    MKMarkerAnnotationView *v = (MKMarkerAnnotationView *)[mapView dequeueReusableAnnotationViewWithIdentifier:cid];
    if (!v) {
        v = [[MKMarkerAnnotationView alloc] initWithAnnotation:annotation reuseIdentifier:cid];
        v.canShowCallout = YES;
    }
    v.annotation = annotation;
    if ([annotation.title isEqualToString:@"起点"]) {
        v.markerTintColor = [UZColorToken ok];
        v.glyphImage = [UIImage systemImageNamed:@"flag.fill"];
    } else {
        v.markerTintColor = [UZColorToken brand];
        v.glyphImage = [UIImage systemImageNamed:@"flag.checkered"];
    }
    return v;
}

- (UIImage *)playbackDotImage {
    static UIImage *image;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(32, 32)];
        image = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            CGContextRef c = ctx.CGContext;
            CGContextSetFillColorWithColor(c, [UIColor colorWithWhite:1 alpha:0.96].CGColor);
            CGContextFillEllipseInRect(c, CGRectMake(0, 0, 32, 32));
            CGContextSetFillColorWithColor(c, [UZColorToken brand].CGColor);
            CGContextFillEllipseInRect(c, CGRectMake(3, 3, 26, 26));
            UIImage *car = [[UIImage systemImageNamed:@"car.fill"] imageWithTintColor:[UIColor whiteColor] renderingMode:UIImageRenderingModeAlwaysOriginal];
            [car drawInRect:CGRectMake(8, 8, 16, 16)];
        }];
    });
    return image;
}

- (void)dealloc {
    [self.displayLink invalidate];
}

@end
