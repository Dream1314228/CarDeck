#import "UZLocationPage.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZStore.h"
#import "UZTrackView.h"

static NSString *const kTrack = @"cc_track_points";

@implementation UZLocationPage

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"位置"
                                                        image:[UIImage systemImageNamed:@"location"]
                                                selectedImage:[UIImage systemImageNamed:@"location.fill"]];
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
    [self addHeader:@"位置与轨迹" subtitle:nil];

    NSDictionary *loc = [UZStore shared].loc;
    NSDictionary *d = [UZStore shared].data;
    double lat = [loc[@"lat"] doubleValue] ?: [d[@"lat"] doubleValue];
    double lng = [loc[@"lng"] doubleValue] ?: [d[@"lng"] doubleValue];
    BOOL has = lat != 0 || lng != 0;
    if (has) [self recordLat:lat lng:lng];

    [self addGroupTitle:@"当前位置" topGap:8];
    NSString *addr = loc[@"address"] ?: loc[@"poiName"] ?: (has ? @"(无地址)" : @"—");
    UIView *card = UZGlass();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 8;
    col.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *a = UZLabel(addr, [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold], [UZColorToken textPrimary]);
    a.numberOfLines = 2;
    [col addArrangedSubview:a];

    NSString *coord = has ? [NSString stringWithFormat:@"%.6f, %.6f", lat, lng] : @"—";
    [col addArrangedSubview:UZLabel(coord, [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular],
                                    [UZColorToken textSecondary])];

    NSString *when = d[@"gpsTime"] ?: d[@"deviceTime"] ?: @"—";
    [col addArrangedSubview:UZLabel([NSString stringWithFormat:@"定位时间 %@　卫星 %@ 颗　信号 %@ dBm",
                                     when, d[@"satNum"] ?: @"—", d[@"signaIntensity"] ?: @"—"],
                                    [UIFont systemFontOfSize:11], [UZColorToken textTertiary])];

    UIButton *map = [UIButton buttonWithType:UIButtonTypeSystem];
    [map setTitle:@"在地图中打开 ›" forState:UIControlStateNormal];
    map.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [map setTitleColor:[UZColorToken brandDeep] forState:UIControlStateNormal];
    map.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    map.tag = has ? 1 : 0;
    [map addTarget:self action:@selector(openMap) forControlEvents:UIControlEventTouchUpInside];
    [col addArrangedSubview:map];

    [card.heightAnchor constraintEqualToConstant:132].active = YES;
    UZPin(col, card, 16);
    [self.stack addArrangedSubview:card];

    // 轨迹
    [self addGroupTitle:@"最近轨迹（本机记录）" topGap:10];
    NSArray *pts = [self points];
    UZTrackView *track = [UZTrackView new];
    track.translatesAutoresizingMaskIntoConstraints = NO;
    [track.heightAnchor constraintEqualToConstant:200].active = YES;
    track.points = pts;
    track.backgroundColor = UIColor.clearColor;
    [self.stack addArrangedSubview:track];

    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *cnt = UZLabel([NSString stringWithFormat:@"已记录 %lu 个点（移动超过 30 m 才记一次）",
                            (unsigned long)pts.count],
                           [UIFont systemFontOfSize:11], [UZColorToken textTertiary]);
    [row addArrangedSubview:cnt];
    UIView *sp = [UIView new];
    [sp setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [row addArrangedSubview:sp];
    UIButton *clear = [UIButton buttonWithType:UIButtonTypeSystem];
    [clear setTitle:@"清空" forState:UIControlStateNormal];
    clear.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    [clear setTitleColor:[UZColorToken danger] forState:UIControlStateNormal];
    [clear addTarget:self action:@selector(clearTrack) forControlEvents:UIControlEventTouchUpInside];
    [row addArrangedSubview:clear];
    [self.stack addArrangedSubview:row];
}

#pragma mark - 轨迹存取

- (NSArray<NSDictionary *> *)points {
    NSArray *a = [NSUserDefaults.standardUserDefaults arrayForKey:kTrack];
    return [a isKindOfClass:NSArray.class] ? a : @[];
}

- (void)savePoints:(NSArray *)pts {
    [NSUserDefaults.standardUserDefaults setObject:pts forKey:kTrack];
}

- (void)recordLat:(double)lat lng:(double)lng {
    NSMutableArray *pts = [[self points] mutableCopy];
    NSDictionary *last = pts.lastObject;
    if (last) {
        double dla = fabs([last[@"lat"] doubleValue] - lat);
        double dln = fabs([last[@"lng"] doubleValue] - lng);
        // 约 30m：纬度 1° ≈ 111km
        if (dla < 0.00027 && dln < 0.00035) return;
    }
    [pts addObject:@{@"lat": @(lat), @"lng": @(lng), @"t": @([[NSDate date] timeIntervalSince1970])}];
    while (pts.count > 300) [pts removeObjectAtIndex:0];
    [self savePoints:pts];
}

- (void)clearTrack {
    [self savePoints:@[]];
    [self rebuild];
}

- (void)openMap {
    NSDictionary *loc = [UZStore shared].loc;
    double lat = [loc[@"lat"] doubleValue], lng = [loc[@"lng"] doubleValue];
    if (lat == 0 && lng == 0) return;
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:
        @"http://maps.apple.com/?ll=%.6f,%.6f&q=我的车", lat, lng]];
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

@end
