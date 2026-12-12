#import "CarDeckWebVC.h"
#import "UZChargeLog.h"
#import <WebKit/WebKit.h>
#import <math.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>
#import "CCAPI.h"
#import "CCSession.h"
#import "UZStore.h"
#import "UZVehicleStatus.h"
#import "UZDesignTokens.h"
#import "CCControl.h"
#import "UZFieldMap.h"
#import "CCEstimator.h"
#import "SettingsVC.h"
#import "UZRouteViewController.h"
#if __has_include("CarDeck-Swift.h")
#import "CarDeck-Swift.h"
#define CARDECK_HAS_SWIFT 1
#else
#define CARDECK_HAS_SWIFT 0
#endif


// A distinct key/bridge avoids mixing control opacity with photo blur or SOH.
static NSString * const CCControlBgOpacityKey = @"uz-control-bg-opacity";
static NSString * const CCTabbarBgOpacityKey = @"uz-tabbar-bg-opacity";
static BOOL CCValidControlBgOpacity(id value) {
    if (![value isKindOfClass:NSNumber.class] ||
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return NO;
    double opacity = [value doubleValue];
    return isfinite(opacity) && opacity >= 0.0 && opacity <= 100.0;
}

@interface CarDeckWebVC () <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *priceRequests;
@property (nonatomic, strong) UIView *backdrop;
@property (nonatomic, assign) BOOL loaded;
@property (nonatomic, assign) BOOL pendingLiveDetails;
@property (nonatomic, copy) NSString *selfTestRequestID;
@property (nonatomic, strong) CLGeocoder *geocoder;
@property (nonatomic, assign) double geoLat;
@property (nonatomic, assign) double geoLng;
@property (nonatomic, assign) BOOL geoAttempted;
@property (nonatomic, assign) BOOL geocoding;
@property (nonatomic, copy) NSString *applePlace;
@property (nonatomic, copy) NSString *appleAddress;
@property (nonatomic, strong) MKMapSnapshotter *mapSnapshotter;
@property (nonatomic, assign) double mapSnapshotLat;
@property (nonatomic, assign) double mapSnapshotLng;
@end

@implementation CarDeckWebVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UZColorToken background];

    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.allowsInlineMediaPlayback = YES;
    // 页面自己声明 maximum-scale/user-scalable，别让 WKWebView 越过它。
    config.ignoresViewportScaleLimits = NO;
    [config.userContentController addScriptMessageHandler:self name:@"cardeck"];

    // 原生层兜底：网页里的双指缩放、双击放大、长按链接预览都不该出现。
    NSString *noZoomJS =
        @"(function(){"
         @"var stop=function(e){e.preventDefault();};"
         @"document.addEventListener('gesturestart',stop,{passive:false});"
         @"document.addEventListener('gesturechange',stop,{passive:false});"
         @"document.addEventListener('gestureend',stop,{passive:false});"
         @"document.addEventListener('dblclick',stop,{passive:false});"
         @"document.addEventListener('contextmenu',function(e){"
           @"var t=e.target;"
           @"if(t&&/^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName))return;"
           @"e.preventDefault();"
         @"},{passive:false});"
        @"})();";
    [config.userContentController addUserScript:
        [[WKUserScript alloc] initWithSource:noZoomJS
                               injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                            forMainFrameOnly:NO]];

    // 网页背后垫一层同色背景：下拉/回弹时露出来的是这层，不是系统白底。
    UIView *backdrop = [UIView new];
    backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    backdrop.backgroundColor = [UZColorToken background];
    [self.view addSubview:backdrop];
    [NSLayoutConstraint activateConstraints:@[
        [backdrop.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [backdrop.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [backdrop.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [backdrop.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
    self.backdrop = backdrop;

    WKWebView *web = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
    web.translatesAutoresizingMaskIntoConstraints = NO;
    web.navigationDelegate = self;
    web.opaque = YES;
    web.allowsLinkPreview = NO;
    web.backgroundColor = [UZColorToken background];
    web.scrollView.backgroundColor = [UZColorToken background];
    web.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    web.scrollView.contentInset = UIEdgeInsetsZero;
    web.scrollView.verticalScrollIndicatorInsets = UIEdgeInsetsZero;
    web.scrollView.showsVerticalScrollIndicator = NO;
    web.scrollView.minimumZoomScale = 1.0;
    web.scrollView.maximumZoomScale = 1.0;
    web.scrollView.zoomScale = 1.0;
    web.scrollView.pinchGestureRecognizer.enabled = NO;
    // 关闭 WKWebView 自身的橡皮筋回弹，避免下拉时露出系统白底；页面滚动仍由 .app 负责。
    web.scrollView.bounces = NO;
    web.scrollView.alwaysBounceVertical = NO;
    [self.view addSubview:web];
    [NSLayoutConstraint activateConstraints:@[
        [web.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [web.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [web.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [web.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
    self.web = web;
    web.UIDelegate = self;
    self.geocoder = [CLGeocoder new];

    NSURL *url = [[NSBundle mainBundle] URLForResource:@"index" withExtension:@"html" subdirectory:@"web"];
    if (url) {
        [web loadFileURL:url allowingReadAccessToURL:[url URLByDeletingLastPathComponent]];
    } else {
        [web loadHTMLString:@"<meta name='viewport' content='width=device-width'><body style='font:16px -apple-system;padding:40px;background:#F5F1E7;color:#17141F'>CarDeck 页面资源没有打进 App。</body>"
                   baseURL:nil];
    }

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeDidUpdate)
                                                 name:UZStoreDidUpdateNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeDidUpdate) name:CCUserProfileDidUpdate object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appWillEnterForeground)
                                                 name:UIApplicationWillEnterForegroundNotification object:nil];
}

- (void)appWillEnterForeground {
    [self refreshIfStale];
}

- (void)refreshIfStale {
    UZStore *st = [UZStore shared];
    if (!st.lastFetchAt || [[NSDate date] timeIntervalSinceDate:st.lastFetchAt] > 15) [st refresh];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.loaded) { [self applySafeArea]; [self pushData]; [self refreshIfStale]; }
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self applySafeArea];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self applySafeArea];
}

- (void)applySafeArea {
    if (!self.loaded || !self.web) return;
    CGFloat top = MAX(0, self.view.safeAreaInsets.top);
    CGFloat bottom = MAX(0, self.view.safeAreaInsets.bottom);
    NSString *js = [NSString stringWithFormat:
        @"document.documentElement.style.setProperty('--native-safe-top','%.0fpx');"
         "document.documentElement.style.setProperty('--native-safe-bottom','%.0fpx');", top, bottom];
    [self.web evaluateJavaScript:js completionHandler:nil];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleDarkContent;
}

- (void)dealloc {
    [self.web.configuration.userContentController removeScriptMessageHandlerForName:@"cardeck"];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - 页面

- (void)openLiveActivityDetails {
    self.pendingLiveDetails = YES;
    if (!self.loaded || !self.web) return;
    [self.web evaluateJavaScript:@"window.CarDeckBridge && window.CarDeckBridge.openLiveDetails && window.CarDeckBridge.openLiveDetails()" completionHandler:nil];
    self.pendingLiveDetails = NO;
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    self.loaded = YES;
    // 导航后 WebKit 可能重建手势，再关一次。
    webView.scrollView.pinchGestureRecognizer.enabled = NO;
    webView.scrollView.minimumZoomScale = 1.0;
    webView.scrollView.maximumZoomScale = 1.0;
    webView.scrollView.zoomScale = 1.0;
    [self applySafeArea];
    [self emitSession];
    [self pushData];
    if (self.pendingLiveDetails) [self openLiveActivityDetails];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    NSLog(@"[CarDeck] web load failed: %@", error);
}

#pragma mark - 数据注入

- (void)storeDidUpdate {
    dispatch_async(dispatch_get_main_queue(), ^{ [self pushData]; });
}

static NSNumber *N(id v) {
    if ([v respondsToSelector:@selector(doubleValue)]) return @([v doubleValue]);
    return @0;
}
static double D(id v) { return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0; }
static BOOL B(id v) { return D(v) != 0; }
static NSString *S(id v, NSString *fallback) {
    if ([v isKindOfClass:NSString.class] && [v length]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    return fallback;
}

static UIColor *WebColorFromHex(NSString *hex) {
    NSString *clean = [[hex ?: @"" stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]]
                       stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (clean.length != 6) return nil;
    unsigned int value = 0;
    if (![[NSScanner scannerWithString:clean] scanHexInt:&value]) return nil;
    return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                           green:((value >> 8) & 0xFF) / 255.0
                            blue:(value & 0xFF) / 255.0
                           alpha:1.0];
}

// car/location 返回 GCJ02；MapKit / CLGeocoder / 苹果地图要 WGS84。
// car/data 本身是 WGS84；MapKit 在国内按 GCJ-02 画图，快照前要加偏。
static void WebGCJ02FromWGS84(double lat, double lng, double *outLat, double *outLng) {
    const double a = 6378245.0;
    const double ee = 0.00669342162296594323;
    double x = lng - 105.0, y = lat - 35.0;
    double dLat = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(fabs(x));
    dLat += (20.0 * sin(6.0 * x * M_PI) + 20.0 * sin(2.0 * x * M_PI)) * 2.0 / 3.0;
    dLat += (20.0 * sin(y * M_PI) + 40.0 * sin(y / 3.0 * M_PI)) * 2.0 / 3.0;
    dLat += (160.0 * sin(y / 12.0 * M_PI) + 320.0 * sin(y * M_PI / 30.0)) * 2.0 / 3.0;
    double dLng = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(fabs(x));
    dLng += (20.0 * sin(6.0 * x * M_PI) + 20.0 * sin(2.0 * x * M_PI)) * 2.0 / 3.0;
    dLng += (20.0 * sin(x * M_PI) + 40.0 * sin(x / 3.0 * M_PI)) * 2.0 / 3.0;
    dLng += (150.0 * sin(x / 12.0 * M_PI) + 300.0 * sin(x / 30.0 * M_PI)) * 2.0 / 3.0;
    double radLat = lat / 180.0 * M_PI;
    double magic = sin(radLat);
    magic = 1 - ee * magic * magic;
    double sqrtMagic = sqrt(magic);
    dLat = (dLat * 180.0) / ((a * (1 - ee)) / (magic * sqrtMagic) * M_PI);
    dLng = (dLng * 180.0) / (a / sqrtMagic * cos(radLat) * M_PI);
    if (outLat) *outLat = lat + dLat;
    if (outLng) *outLng = lng + dLng;
}

// car/location 返回 GCJ02；CLGeocoder / 苹果地图 URL 用 WGS84，这里只在缺失时兜底转换。
static void WebWGS84FromGCJ02(double lat, double lng, double *outLat, double *outLng) {
    const double a = 6378245.0;
    const double ee = 0.00669342162296594323;
    double x = lng - 105.0, y = lat - 35.0;
    double dLat = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(fabs(x));
    dLat += (20.0 * sin(6.0 * x * M_PI) + 20.0 * sin(2.0 * x * M_PI)) * 2.0 / 3.0;
    dLat += (20.0 * sin(y * M_PI) + 40.0 * sin(y / 3.0 * M_PI)) * 2.0 / 3.0;
    dLat += (160.0 * sin(y / 12.0 * M_PI) + 320.0 * sin(y * M_PI / 30.0)) * 2.0 / 3.0;
    double dLng = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(fabs(x));
    dLng += (20.0 * sin(6.0 * x * M_PI) + 20.0 * sin(2.0 * x * M_PI)) * 2.0 / 3.0;
    dLng += (20.0 * sin(x * M_PI) + 40.0 * sin(x / 3.0 * M_PI)) * 2.0 / 3.0;
    dLng += (150.0 * sin(x / 12.0 * M_PI) + 300.0 * sin(x / 30.0 * M_PI)) * 2.0 / 3.0;
    double radLat = lat / 180.0 * M_PI;
    double magic = sin(radLat);
    magic = 1 - ee * magic * magic;
    double sqrtMagic = sqrt(magic);
    dLat = (dLat * 180.0) / ((a * (1 - ee)) / (magic * sqrtMagic) * M_PI);
    dLng = (dLng * 180.0) / (a / sqrtMagic * cos(radLat) * M_PI);
    if (outLat) *outLat = lat - dLat;
    if (outLng) *outLng = lng - dLng;
}

static NSString *ClockFrom(NSString *v) {
    if (![v isKindOfClass:NSString.class] || v.length < 19) return @"—";
    return [v substringWithRange:NSMakeRange(11, 8)];
}

// car/data 的口径：driverDoorLock = 0 是已锁，1 是未锁。
// 允许用户在字段解释里改文案，改过就按文案判断，没改按数值取反。
static BOOL WebLocked(NSDictionary *d) {
    id raw = d[@"driverDoorLock"];
    if (raw == nil || raw == NSNull.null) return NO;
    NSString *label = [[UZFieldMap shared] labelFor:@"driverDoorLock" raw:raw fallback:@""];
    if (label.length) {
        if ([label containsString:@"未"] || [label containsString:@"解"] || [label containsString:@"开"]) return NO;
        if ([label containsString:@"锁"]) return YES;
    }
    return !B(raw);
}

// 空调只看开关量；airConditioningSetTemperature 在关空调后仍会保留 23℃，
// 不能拿它判断空调是否运行。
static BOOL WebAirOn(NSDictionary *d) {
    id a = d[@"airStatus"];
    id b = d[@"airSystemStatus"];
    return (a != nil && a != NSNull.null && B(a)) || (b != nil && b != NSNull.null && B(b));
}

static NSString *AirRecycleText(id v) {
    double n = D(v);
    if (n == 0) return @"外循环";
    if (n == 1) return @"内循环";
    if (n == 2) return @"自动";
    return @"—";
}

// 座椅加热有效档位一般为 1–3；6 是无效/未装备哨兵值，不能当开启。
static BOOL SeatHeatOn(id v) {
    double n = D(v);
    return n >= 1 && n <= 3;
}

// networkType 是枚举编号，接口没给出可靠映射；不要冒充 4G/5G。
static NSString *NetworkTypeText(id v) {
    if (v == nil || v == NSNull.null) return @"—";
    return [NSString stringWithFormat:@"类型 %@", S(v, @"—")];
}

static NSString *RawText(id v) {
    if (!v || v == [NSNull null]) return @"—";
    if ([v isKindOfClass:NSString.class]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    NSData *jd = [NSJSONSerialization dataWithJSONObject:@[v] options:0 error:NULL];
    if (jd) {
        NSString *j = [[NSString alloc] initWithData:jd encoding:NSUTF8StringEncoding];
        if (j.length > 2) {
            NSString *inside = [j substringWithRange:NSMakeRange(1, j.length - 2)];
            return inside; // 网页折叠显示摘要，展开后保留完整原始内容。
        }
    }
    return [v description] ?: @"—";
}

static NSString *RawUnit(NSString *key) {
    // 仅明确的标量字段有单位；未知/报警/状态/编号/列表一律不猜。
    static NSDictionary<NSString *, NSString *> *units;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        units = @{
            @"acPowerExternalVal":@"V", @"acPowerLimitVal":@"A", @"totalCurrent":@"A",
            @"totalVoltage":@"V", @"batteryVoltage":@"V", @"maxVoltageBattery":@"V", @"minVoltageBattery":@"V",
            @"remainPower":@"%", @"remainingFuel":@"%", @"soc":@"%", @"socDsp":@"%", @"chargeSoc":@"%",
            @"fuelConsumption100km":@"L/100km", @"insulateResistance":@"kΩ", @"airConditioningHairRatings":@"档",
            @"signaIntensity":@"dBm", @"alti":@"m", @"heading":@"°", @"satNum":@"颗", @"chargDeltMins":@"min",
            @"totalOdometer":@"km", @"remainedOilMile":@"km", @"remainedPowerMile":@"km", @"totalResidualMileage":@"km", @"igniteCumulativeMileage":@"km",
            @"environmentalTemp":@"°C", @"vehicleTemperature":@"°C", @"engineWaterTemp":@"°C", @"airConditioningSetTemperature":@"°C",
            @"maxTemperatureValue":@"°C", @"minTemperatureValue":@"°C",
            @"leftFrontTireTemperature":@"°C", @"rightFrontTireTemperature":@"°C", @"leftRearTireTemperature":@"°C", @"rightRearTireTemperature":@"°C",
            @"lfTyrePressure":@"kPa", @"rfTyrePressure":@"kPa", @"lrTyrePressure":@"kPa", @"rrTyrePressure":@"kPa",
            @"dcacRealPower":@"kW", @"dcacMaxPower":@"kW", @"speed":@"km/h",
            @"leftAnteriorWindowDegree":@"%", @"rightAnteriorWindowDegree":@"%", @"leftRearWindowDegree":@"%", @"rightRearWindowDegree":@"%"
        };
    });
    return units[key] ?: @"";
}

- (void)updateMapSnapshotForLat:(double)lat lng:(double)lng {
    if (lat == 0 || lng == 0) return;
    if (fabs(lat - self.mapSnapshotLat) < 0.00008 && fabs(lng - self.mapSnapshotLng) < 0.00008) return;
    self.mapSnapshotLat = lat;
    self.mapSnapshotLng = lng;
    [self.mapSnapshotter cancel];

    double mapLat = lat, mapLng = lng;
    WebGCJ02FromWGS84(lat, lng, &mapLat, &mapLng);
    MKMapSnapshotOptions *options = [MKMapSnapshotOptions new];
    options.region = MKCoordinateRegionMakeWithDistance(CLLocationCoordinate2DMake(mapLat, mapLng), 1200, 800);
    options.size = CGSizeMake(360, 146);
    options.scale = MIN(2.0, [UIScreen mainScreen].scale);
    options.mapType = MKMapTypeStandard;
    options.showsPointsOfInterest = YES;

    MKMapSnapshotter *snapshotter = [[MKMapSnapshotter alloc] initWithOptions:options];
    self.mapSnapshotter = snapshotter;
    __weak typeof(self) w = self;
    [snapshotter startWithCompletionHandler:^(MKMapSnapshot *snapshot, NSError *error) {
        if (!snapshot || error) {
            // 网络/地图服务暂时失败时清掉坐标缓存，下次刷新还能重试。
            w.mapSnapshotLat = 0;
            w.mapSnapshotLng = 0;
            return;
        }
        NSData *png = UIImagePNGRepresentation(snapshot.image);
        if (!png.length) return;
        NSString *b64 = [png base64EncodedStringWithOptions:0];
        if (!b64.length) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!w.web) return;
            NSString *js = [NSString stringWithFormat:
                @"window.CarDeckBridge && window.CarDeckBridge.applyMapSnapshot('%@');", b64];
            [w.web evaluateJavaScript:js completionHandler:nil];
        });
    }];
}

- (void)resolveApplePlaceForLat:(double)lat lng:(double)lng {
    if (lat == 0 && lng == 0) return;
    BOOL same = fabs(lat - self.geoLat) < 0.0004 && fabs(lng - self.geoLng) < 0.0004;
    if (same && self.geoAttempted) return;
    if (self.geocoding) return;

    self.geoLat = lat;
    self.geoLng = lng;
    self.geoAttempted = YES;
    self.geocoding = YES;
    __weak typeof(self) weakSelf = self;
    CLLocation *location = [[CLLocation alloc] initWithLatitude:lat longitude:lng];
    [self.geocoder reverseGeocodeLocation:location
                        preferredLocale:[NSLocale localeWithLocaleIdentifier:@"zh_CN"]
                      completionHandler:^(NSArray<CLPlacemark *> *placemarks, NSError *error) {
        typeof(self) self_ = weakSelf;
        if (!self_) return;
        self_.geocoding = NO;
        CLPlacemark *pm = placemarks.firstObject;
        if (!pm) return;
        NSString *name = pm.name.length ? pm.name : (pm.thoroughfare.length ? pm.thoroughfare : pm.locality);
        NSMutableArray *address = [NSMutableArray array];
        for (NSString *part in @[pm.country ?: @"", pm.administrativeArea ?: @"", pm.locality ?: @"",
                                 pm.subLocality ?: @"", pm.thoroughfare ?: @"", pm.subThoroughfare ?: @""]) {
            if (part.length && ![address containsObject:part]) [address addObject:part];
        }
        self_.applePlace = name.length ? name : @"车辆位置";
        self_.appleAddress = address.count ? [address componentsJoinedByString:@" · "] : self_.applePlace;
        [self_ pushData];
    }];
}

#pragma mark - 会话（唯一登录态来源）

/// 当前会话快照：登录态、资料、车辆、控车码，全部从 CCSession + 车况缓存得来。
- (NSDictionary *)sessionPayload {
    NSDictionary *sess = [CCSession current];
    BOOL signedIn = [CCSession hasCredentials];
    UZStore *st = [UZStore shared];
    NSString *model = S(st.detail[@"carName"], S(st.detail[@"seriesName"], @""));
    NSString *plate = @"";
    if (signedIn) {
        if (!model.length) model = S(sess[@"model"], @"");
        if (!plate.length) plate = S(sess[@"licensePlate"], @"");
        // 已知车型/车牌回写会话：冷启动先显示上次的值，不必等车况回来。
        [CCSession updateProfileName:nil avatar:nil model:model plate:plate];
    }
    NSMutableDictionary *p = [NSMutableDictionary dictionary];
    p[@"signedIn"] = @(signedIn);
    p[@"userName"] = signedIn ? S(sess[@"userName"], @"") : @"";
    p[@"userAvatar"] = signedIn ? S(sess[@"userAvatar"], @"") : @"";
    p[@"carId"] = signedIn ? S(sess[@"carId"], @"") : @"";
    p[@"model"] = signedIn && model.length ? model : @"未获取";
    p[@"licensePlate"] = signedIn ? plate : @"";
    p[@"pinSet"] = @([CCControl hasPin]);
    p[@"hasData"] = @(st.status != nil);
    // 账户代数：网页据此丢弃迟到的旧会话（例如退出后迟到的已登录快照）。
    p[@"generation"] = @([CCSession generation]);
    return p;
}

/// 统一下发会话：页面加载完成、登录成功/失败、退出、手填保存、资料刷新都会走这里。
- (void)emitSession {
    if (!self.web) return;
    NSDictionary *p = [self sessionPayload];
    NSData *json = [NSJSONSerialization dataWithJSONObject:p options:0 error:NULL];
    if (!json.length) return;
    NSString *payload = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    [self.web evaluateJavaScript:[NSString stringWithFormat:@"window.CarDeckBridge && window.CarDeckBridge.session(%@);", payload]
               completionHandler:nil];
}

- (void)pushData {
    if (!self.loaded || !self.web) return;
    // 登录态只由 CCSession 决定：先下发会话，没凭据就没有账户数据可推。
    [self emitSession];
#if CARDECK_HAS_SWIFT
    if (@available(iOS 16.2, *)) {
        NSDictionary *prefs = [CarDeckLiveActivityBridge preferences];
        NSData *prefsData = [NSJSONSerialization dataWithJSONObject:prefs options:0 error:NULL];
        NSString *prefsJSON = prefsData ? [[NSString alloc] initWithData:prefsData encoding:NSUTF8StringEncoding] : @"{}";
        NSString *prefsJS = [NSString stringWithFormat:@"window.CarDeckBridge && window.CarDeckBridge.applyNative ? window.CarDeckBridge.applyNative(%@) : 0", prefsJSON];
        [self.web evaluateJavaScript:prefsJS completionHandler:nil];
    }
#endif
    if (![CCSession hasCredentials]) return;
    UZStore *st = [UZStore shared];
    UZVehicleStatus *s = st.status;
    NSDictionary *d = st.data ?: @{};
    NSDictionary *loc = st.loc ?: @{};

    NSMutableDictionary *p = [NSMutableDictionary dictionary];
    p[@"online"] = @(st.online);
    p[@"fresh"] = s ? [s freshnessDescription] : @"暂无数据";
    // Only show a model actually returned by vehicle detail (not status-model fallbacks).
    NSString *actualModel = S(st.detail[@"carName"], S(st.detail[@"seriesName"], @""));
    p[@"model"] = actualModel.length ? actualModel : @"未获取";
    p[@"licensePlate"] = @""; // No proven plate field in offline API evidence.
    p[@"soc"] = @(s.soc);
    p[@"kwh"] = @(s.remainingEnergyKWh);
    p[@"range"] = @(s.totalRangeKm);
    p[@"ev"] = @(s.electricRangeKm);
    p[@"fuelRange"] = @(s.fuelRangeKm);
    p[@"fuel"] = @(s.fuelEstimateL);
    NSDictionary *fuelInfo = [CCEstimator fuel:d];
    p[@"fuelPercent"] = @([fuelInfo[@"pct"] doubleValue]);
    p[@"odo"] = @(s.odometerKm);
    p[@"cabin"] = @(s.cabinTemp);
    p[@"outside"] = @(s.outsideTemp);
    p[@"temp"] = @(s.acSetTemp > 0 ? s.acSetTemp : 23);
    p[@"fan"] = @(D(d[@"airConditioningHairRatings"]));
    p[@"mode"] = @(MAX(0, MIN(2, D(d[@"airConditioningHairDirection"]))));
    p[@"health"] = @(s.soh);
    p[@"auxVoltage"] = @(s.auxVoltage);
    p[@"auxVerdict"] = S(s.auxVerdict, @"正常");
    p[@"sohFoot"] = S(s.sohConfidence, @"待充电采样");
    NSString *sohStore = [[NSUserDefaults standardUserDefaults] stringForKey:@"uz-soh-store"];
    if (sohStore.length) p[@"sohStore"] = sohStore;
    id controlBgOpacity = [[NSUserDefaults standardUserDefaults] objectForKey:CCControlBgOpacityKey];
    if (CCValidControlBgOpacity(controlBgOpacity)) p[@"controlBgOpacity"] = controlBgOpacity;
    id tabbarBgOpacity = [[NSUserDefaults standardUserDefaults] objectForKey:CCTabbarBgOpacityKey];
    // Do not send a default when absent: preserve any valid web-only saved value.
    if (CCValidControlBgOpacity(tabbarBgOpacity)) p[@"tabbarBgOpacity"] = tabbarBgOpacity;
    // 凭据回填：网页「连接与凭据」面板要能直接看到 carId 与 token（本机内，不发网络）
    if ([CCAPI carId].length) p[@"carId"] = [CCAPI carId];
    if ([CCAPI accessToken].length) p[@"credAccess"] = [CCAPI accessToken];
    if ([CCAPI refreshToken].length) p[@"credRefresh"] = [CCAPI refreshToken];
    p[@"serviceFoot"] = [NSString stringWithFormat:@"保养剩 %ld km", (long)s.serviceLeftKm];
    p[@"locked"] = @(WebLocked(d));
    p[@"climate"] = @(WebAirOn(d));
    p[@"trunk"] = @(B(d[@"trunk"]));
    p[@"hood"] = @(B(d[@"hood"]));
    p[@"sunroof"] = @(B(d[@"sunroof"]));
    p[@"gunType"] = S(s.chargeGunType, @"unknown");
    p[@"gunTypeText"] = S(s.chargeGunTypeText, @"类型未上报");
    p[@"gunHint"] = S(s.chargeGunHint, @"");
    p[@"acCode"] = @(s.chargeAcCode);
    p[@"dcCode"] = @(s.chargeDcCode);
    // 车辆体检：官方 17 项同口径，本地算，不写服务端检测记录
    p[@"checkup"] = [CCEstimator checkup:d] ?: @{};

    NSArray *doorKeys = @[@"leftFrontDoor", @"rightFrontDoor", @"leftRearDoor", @"rightRearDoor"];
    NSArray *winKeys = @[@"leftAnteriorWindowDegree", @"rightAnteriorWindowDegree",
                          @"leftRearWindowDegree", @"rightRearWindowDegree"];
    NSArray *winBoolKeys = @[@"diverWindow", @"passengerWindow", @"leftRearWindow", @"rightRearWindow"];
    NSMutableArray *doors = [NSMutableArray array], *wins = [NSMutableArray array];
    for (NSUInteger i = 0; i < 4; i++) {
        [doors addObject:@(B(d[doorKeys[i]]) ? 1 : 0)];
        double w = D(d[winKeys[i]]);
        if (d[winKeys[i]] == nil && B(d[winBoolKeys[i]])) w = 100;
        [wins addObject:@(MAX(0, MIN(100, w)))];
    }
    p[@"doors"] = doors;
    p[@"windows"] = wins;

    UZBatteryCellInfo *ci = s.cellInfo;
    NSNumber *maxCellNum = d[@"maxVoltageBatteryNum"] ?: @0;
    NSNumber *minCellNum = d[@"minVoltageBatteryNum"] ?: @0;
    double maxTemp = D(d[@"maxTemperatureValue"]);
    double minTemp = D(d[@"minTemperatureValue"]);
    NSNumber *maxTempProbe = d[@"maxTemperatureProbe"] ?: @0;
    NSNumber *minTempProbe = d[@"minTemperatureProbe"] ?: @0;
    BOOL insulationAlarm = B(d[@"insulationAlarm"]);
    p[@"battery"] = @{
        @"packVoltage": @(ci.packVoltage ?: D(d[@"totalVoltage"])),
        @"maxVoltage": @(ci.allMaxVoltage > 0 ? ci.allMaxVoltage : ci.maxVoltage),
        @"minVoltage": @(ci.allMinVoltage > 0 ? ci.allMinVoltage : ci.minVoltage),
        @"maxCell": @(ci.allMaxIndex > 0 ? ci.allMaxIndex : [maxCellNum integerValue]),
        @"minCell": @(ci.allMinIndex > 0 ? ci.allMinIndex : [minCellNum integerValue]),
        @"delta": @(ci.allDeltaMv > 0 ? ci.allDeltaMv : ci.packDeltaMv),
        @"mainDelta": @(ci.packDeltaMv),
        @"outlierCount": @(ci.outlierCount),
        @"outlierText": S(ci.outlierText, @"无"),
        @"stdDev": @(ci.stdDevMv),
        @"consistency": @(ci.consistencyScore),
        @"tempRange": S(ci.temperatureRange, @"—"),
        @"charging": @(s.chargingOn),
        @"gun": S(s.chargeGun, @"未连接"),
        @"gunType": S(s.chargeGunType, @"unknown"),
        @"gunTypeText": S(s.chargeGunTypeText, @"类型未上报"),
        @"gunHint": S(s.chargeGunHint, @""),
        @"acIn": @(s.chargeAcIn),
        @"dcIn": @(s.chargeDcIn),
        @"acCode": @(s.chargeAcCode),
        @"dcCode": @(s.chargeDcCode),
        @"gunIn": @(s.chargeGunIn),
        @"power": @(s.chargePowerKw),
        @"powerCar": @(s.chargePowerCarKw),
        @"stalePower": @(s.chargeStaleKw),
        @"maxPower": @(s.chargeMaxKw > 0 ? s.chargeMaxKw : D(d[@"dcacMaxPower"])),
        @"volt": @(s.chargeVolt),
        @"amp": @(s.chargeAmp),
        @"acVolt": @(s.chargeAcVolt),
        @"limit": @(s.chargeLimitA > 0 ? s.chargeLimitA : D(d[@"acPowerLimitVal"])),
        @"minutes": @(s.chargeMinutes),
        @"heating": @(B(d[@"batteryHeatingStatus"])),
        @"insulation": insulationAlarm ? @"告警" : @"正常",
        @"maxTemp": @(maxTemp),
        @"minTemp": @(minTemp),
        @"maxTempProbe": maxTempProbe,
        @"minTempProbe": minTempProbe
    };
    NSDictionary *tireData = [CCEstimator tires:d];
    NSDictionary *tireWheels = tireData[@"sensors"];
    NSMutableArray *tirePressures = [NSMutableArray array], *tireTemps = [NSMutableArray array], *tireWarnings = [NSMutableArray array];
    for (NSString *corner in @[@"lf", @"rf", @"lr", @"rr"]) {
        NSDictionary *wheel = tireWheels[corner];
        [tirePressures addObject:wheel[@"pressure"] ?: NSNull.null];
        [tireTemps addObject:wheel[@"temp"] ?: NSNull.null];
        [tireWarnings addObject:wheel[@"warning"] ?: NSNull.null];
    }
    p[@"tires"] = tirePressures;
    p[@"tireTemps"] = tireTemps;
    p[@"tireWarnings"] = tireWarnings;
    p[@"tyrePressureStatus"] = tireData[@"tyrePressureStatus"] ?: NSNull.null;
    p[@"tireTemperatureStatus"] = tireData[@"tireTemperatureStatus"] ?: NSNull.null;
    p[@"tireVerdict"] = S(tireData[@"verdict"], @"—");

    NSArray *modeNames = @[@"自动", @"制冷", @"通风"];
    NSInteger mode = (NSInteger)MAX(0, MIN(2, D(d[@"airConditioningHairDirection"])));
    p[@"cabinData"] = @{
        @"cabin": @(s.cabinTemp),
        @"outside": @(s.outsideTemp),
        @"setTemp": @(s.acSetTemp),
        @"on": @(WebAirOn(d)),
        @"fan": @(D(d[@"airConditioningHairRatings"])),
        @"modeName": modeNames[mode],
        @"recycle": AirRecycleText(d[@"airRecycleStatus"]),
        @"defrost": @(B(d[@"frontDefrosterSwitch"])),
        @"seat": @(SeatHeatOn(d[@"driverSeatHeatStatus"]) || SeatHeatOn(d[@"driverSeatAirStatus"]))
    };

    NSString *lockMethod = [d[@"doorLockMethod"] isKindOfClass:NSString.class] ? d[@"doorLockMethod"] : @"—";
    p[@"bodySettings"] = @{
        @"lockMethod": lockMethod,
        @"leaveLock": @(B(d[@"keyLeaveAutomaticLock"])),
        @"approachUnlock": @(B(d[@"keyCloseAutomaticUnlock"])),
        @"lockSound": @(B(d[@"soundPromptForSuccessfulOcclusion"]))
    };

    NSDictionary *motor = [d[@"driveMotorData"] isKindOfClass:NSArray.class]
        ? [d[@"driveMotorData"] firstObject] : nil;
    p[@"driveData"] = @{
        @"speed": @(s.speedKmh),
        @"gear": @[@"—", @"P", @"R", @"N", @"D", @"S", @"—", @"P"][MIN(7, MAX(0, s.gear))],
        @"brake": S(s.parkingBrake, @"—"),
        @"engine": S(s.engineState, @"—"),
        @"coolant": @(s.coolantTemp),
        @"odo": @(s.odometerKm),
        @"serviceLeft": @(s.serviceLeftKm),
        @"serviceDays": @(s.serviceLeftDays),
        @"sat": @(s.satelliteCount),
        @"signal": @(s.signalDbm),
        @"abs": @(B(d[@"absStatus"])),
        @"esp": @(B(d[@"vehicleStabilityControlSystemStatus"])),
        @"brakeFluid": @(B(d[@"brakeFluidStatus"])),
        @"seatbelt": @(B(d[@"driverBuckleSwitch"])),
        @"passengerBelt": @(B(d[@"passengerBuckleSwitch"])),
        @"nextService": @(s.nextServiceKm),
        @"engineSpeed": @(D(d[@"engineSpeed"])),
        @"motorSpeed": @(D(motor[@"revolutionSpeed"])),
        @"motorTemp": @(D(motor[@"temperature"])),
        @"controllerTemp": @(D(motor[@"controllerTemperature"]))
    };

    // 坐标系统一：car/data 是 WGS84；car/location 是 GCJ02，不能直接喂 MapKit。
    double wgsLat = D(d[@"lat"]), wgsLng = D(d[@"lng"]);
    if (!wgsLat || !wgsLng) {
        double gcjLat = D(loc[@"lat"]), gcjLng = D(loc[@"lng"]);
        if (gcjLat && gcjLng) WebWGS84FromGCJ02(gcjLat, gcjLng, &wgsLat, &wgsLng);
    }
    NSString *locAddress = S(loc[@"address"], @"");
    if (wgsLat && wgsLng) {
        self.geoLat = wgsLat;
        self.geoLng = wgsLng;
        [self updateMapSnapshotForLat:wgsLat lng:wgsLng];
        // 官方 location.address 已经是中文，优先用；只有缺失时才让 Apple 反查。
        if (!locAddress.length) [self resolveApplePlaceForLat:wgsLat lng:wgsLng];
    }
    BOOL appleSame = fabs(wgsLat - self.geoLat) < 0.0004 && fabs(wgsLng - self.geoLng) < 0.0004;
    NSString *placeName = S(loc[@"poiName"], locAddress.length ? locAddress : ((appleSame && self.applePlace.length) ? self.applePlace : @"车辆位置"));
    NSString *placeAddress = locAddress.length ? locAddress : ((appleSame && self.appleAddress.length) ? self.appleAddress : @"—");
    NSString *vin = s.vin.length > 6 ? [s.vin substringFromIndex:s.vin.length - 6] : @"—";
    NSString *carId = S(d[@"carId"], @"—");
    NSString *carIdDisplay = carId;
    if (carId.length > 8) {
        NSString *head = [carId substringToIndex:4];
        NSString *tail = [carId substringFromIndex:carId.length - 4];
        carIdDisplay = [NSString stringWithFormat:@"%@···%@", head, tail];
    }
    NSInteger gpsAge = s.telemetryAt ? MAX(0, (NSInteger)(-[s.telemetryAt timeIntervalSinceNow] / 60.0)) : -1;
    p[@"commData"] = @{
        @"lat": (wgsLat && wgsLng) ? [NSString stringWithFormat:@"%.5f", wgsLat] : @"—",
        @"lng": (wgsLat && wgsLng) ? [NSString stringWithFormat:@"%.5f", wgsLng] : @"—",
        @"gpsAge": @(gpsAge),
        @"gpsFresh": @(gpsAge >= 0 && gpsAge <= 5),
        @"placeName": placeName,
        @"address": placeAddress,
        @"sat": @(s.satelliteCount),
        @"signal": @(s.signalDbm),
        @"network": NetworkTypeText(d[@"networkType"]),
        @"networkRaw": S(d[@"networkType"], @"—"),
        @"vin": [NSString stringWithFormat:@"···%@", vin],
        @"carId": carIdDisplay,
        @"gpsTime": ClockFrom(S(d[@"gpsTime"], @"")),
        @"deviceTime": ClockFrom(S(d[@"deviceTime"], @"")),
        @"lastLoginTime": ClockFrom(S(d[@"lastLoginTime"], @"")),
        @"ignitionTime": ClockFrom(S(d[@"ignitionTime"], @"")),
        @"heading": @(D(d[@"heading"])),
        @"alti": @(D(d[@"alti"])),
        @"validGps": @(B(d[@"isValidGps"]) || B(d[@"validGps"])),
        @"protocol": @(D(d[@"protocolVer"])),
        @"online": @(st.online)
    };

    p[@"auxData"] = @{
        @"lowBeam": @(B(d[@"lowBeam"])),
        @"highBeam": @(B(d[@"highBeam"])),
        @"position": @(B(d[@"positionLamp"])),
        @"frontFog": @(B(d[@"frontFoglamp"])),
        @"rearFog": @(B(d[@"rearFoglamp"])),
        @"hazard": @(B(d[@"dangerousLightStatus"])),
        @"turnLeft": @(B(d[@"turnLndicatorLeft"])),
        @"turnRight": @(B(d[@"turnLndicatorRight"])),
        @"sentry": @(B(d[@"sentryModeStatus"])),
        @"valet": @(B(d[@"valetModeStatus"])),
        @"radar": @(B(d[@"reverseRadarStatus"])),
        @"batteryAlarm": @(B(d[@"batteryAlarm"])),
        @"motorFault": @(D(d[@"driveMotorFaultCount"])),
        @"engineFault": @(D(d[@"engineFaultCount"])),
        @"otherFault": @(D(d[@"otherFaultCount"])),
        @"maxAlarm": @(D(d[@"maxAlarmLevel"]))
    };

    NSMutableArray *more = [NSMutableArray array];
    void (^row)(NSString *, NSString *, NSString *) = ^(NSString *k, NSString *v, NSString *n) {
        [more addObject:@[k ?: @"", v ?: @"—", n ?: @""]];
    };
    row(@"发动机转速", [NSString stringWithFormat:@"%.0f rpm", D(d[@"engineSpeed"])], @"engineSpeed");
    row(@"驱动电机", [NSString stringWithFormat:@"%.0f rpm · %.0f °C", D(motor[@"revolutionSpeed"]), D(motor[@"temperature"])], @"driveMotorData");
    row(@"电机控制器", [NSString stringWithFormat:@"%.0f °C", D(motor[@"controllerTemperature"])], @"controllerTemperature");
    row(@"ABS", B(d[@"absStatus"]) ? @"告警" : @"正常", @"absStatus");
    row(@"车身稳定", B(d[@"vehicleStabilityControlSystemStatus"]) ? @"告警" : @"正常", @"vehicleStabilityControlSystemStatus");
    row(@"制动液", B(d[@"brakeFluidStatus"]) ? @"偏低" : @"正常", @"brakeFluidStatus");
    row(@"主驾安全带", B(d[@"driverBuckleSwitch"]) ? @"已系" : @"未系", @"driverBuckleSwitch");
    row(@"副驾安全带", B(d[@"passengerBuckleSwitch"]) ? @"已系" : @"未系", @"passengerBuckleSwitch");
    row(@"倒车雷达", B(d[@"reverseRadarStatus"]) ? @"报警" : @"正常", @"reverseRadarStatus");
    row(@"哨兵模式", B(d[@"sentryModeStatus"]) ? @"开启" : @"关闭", @"sentryModeStatus");
    row(@"代客模式", B(d[@"valetModeStatus"]) ? @"开启" : @"关闭", @"valetModeStatus");
    row(@"最高告警", [NSString stringWithFormat:@"%.0f", D(d[@"maxAlarmLevel"])], @"maxAlarmLevel");
    row(@"近光 / 远光", [NSString stringWithFormat:@"%@ / %@", B(d[@"lowBeam"]) ? @"开" : @"关", B(d[@"highBeam"]) ? @"开" : @"关"], @"lowBeam / highBeam");
    row(@"示廓 / 雾灯", [NSString stringWithFormat:@"%@ / %@", B(d[@"positionLamp"]) ? @"开" : @"关", (B(d[@"frontFoglamp"]) || B(d[@"rearFoglamp"])) ? @"开" : @"关"], @"positionLamp / foglamp");
    row(@"双闪 / 转向", [NSString stringWithFormat:@"%@ / %@", B(d[@"dangerousLightStatus"]) ? @"开" : @"关", (B(d[@"turnLndicatorLeft"]) || B(d[@"turnLndicatorRight"])) ? @"开" : @"关"], @"dangerousLightStatus / turn");
    row(@"电池加热", B(d[@"batteryHeatingStatus"]) ? @"开启" : @"关闭", @"batteryHeatingStatus");
    row(@"充电预约", B(d[@"chargeReservationStatus"]) ? @"开启" : @"关闭", @"chargeReservationStatus");
    row(@"低电量告警", B(d[@"socLowAlarm"]) ? @"有" : @"无", @"socLowAlarm");
    row(@"单体过压 / 欠压", [NSString stringWithFormat:@"%@ / %@", B(d[@"singleBatteryOverVoltageAlarm"]) ? @"有" : @"无", B(d[@"singleBatteryUnderVoltageAlarm"]) ? @"有" : @"无"], @"singleBattery...");
    row(@"温度差异告警", B(d[@"temperatureDifferenceAlarm"]) ? @"有" : @"无", @"temperatureDifferenceAlarm");
    row(@"绝缘 / 互锁", [NSString stringWithFormat:@"%@ / %@", B(d[@"insulationAlarm"]) ? @"告警" : @"正常", B(d[@"highVoltageInterlockStateAlarm"]) ? @"告警" : @"正常"], @"insulationAlarm / highVoltageInterlockStateAlarm");
    row(@"电机 / 发动机故障", [NSString stringWithFormat:@"%.0f / %.0f", D(d[@"driveMotorFaultCount"]), D(d[@"engineFaultCount"])], @"faultCount");
    row(@"其他故障", [NSString stringWithFormat:@"%.0f", D(d[@"otherFaultCount"])], @"otherFaultCount");
    row(@"GPS 有效", (B(d[@"isValidGps"]) || B(d[@"validGps"])) ? @"是" : @"否", @"isValidGps");
    row(@"设备时间", S(d[@"deviceTime"], @"—"), @"deviceTime");
    row(@"协议版本", [NSString stringWithFormat:@"%.0f", D(d[@"protocolVer"])], @"protocolVer");
    row(@"锁车方式", lockMethod, @"doorLockMethod");
    row(@"离车落锁", B(d[@"keyLeaveAutomaticLock"]) ? @"开启" : @"关闭", @"keyLeaveAutomaticLock");
    row(@"近车解锁", B(d[@"keyCloseAutomaticUnlock"]) ? @"开启" : @"关闭", @"keyCloseAutomaticUnlock");
    row(@"锁车提示音", B(d[@"soundPromptForSuccessfulOcclusion"]) ? @"开启" : @"关闭", @"soundPromptForSuccessfulOcclusion");
    p[@"moreRows"] = more;

    NSInteger hour = [[NSCalendar currentCalendar] component:NSCalendarUnitHour fromDate:[NSDate date]];
    NSString *greet = hour < 11 ? @"早上好" : (hour < 18 ? @"下午好" : @"晚上好");
    p[@"greeting"] = greet;
    // v1.20.0：登录后的显示名推到页面，资料卡与问候语都用它。
    p[@"userName"] = [CCAPI userName] ?: @"";
    p[@"userAvatar"] = [CCAPI userAvatar] ?: @"";
    NSInteger cellCount = s.cells.count ?: ci.cellCount;
    double allDelta = ci.allDeltaMv > 0 ? ci.allDeltaMv : ci.packDeltaMv;
    NSString *cellCopy = ci.outlierCount > 0
        ? [NSString stringWithFormat:@"%ld 节中 %ld 节离群，最大压差 %.0f mV", (long)cellCount, (long)ci.outlierCount, allDelta]
        : [NSString stringWithFormat:@"%ld 节单体压差 %.0f mV", (long)cellCount, allDelta];
    BOOL anyDoorOpen = B(d[@"leftFrontDoor"]) || B(d[@"rightFrontDoor"]) ||
                       B(d[@"leftRearDoor"]) || B(d[@"rightRearDoor"]);
    p[@"statusCopy"] = s ? [NSString stringWithFormat:@"%@；车门车窗 %@。", cellCopy, anyDoorOpen ? @"有开启" : @"全关"] : @"正在等待车机数据。";
    NSString *battCopy = ci.outlierCount > 0
        ? [NSString stringWithFormat:@"电池 %ld 节离群", (long)ci.outlierCount]
        : @"电池正常";
    p[@"healthCopy"] = s ? [NSString stringWithFormat:@"%@；胎压%@；12V %@；%@。",
                            battCopy, S(s.tireVerdict, @"—"), S(s.auxVerdict, @"—"),
                            WebLocked(d) ? @"车辆已锁" : @"车辆未锁"] : @"正在等待车机数据。";

    p[@"cloudTrips"] = st.trips ?: @[];
    p[@"tripsAt"] = st.tripsAt ? @([st.tripsAt timeIntervalSince1970] * 1000.0) : @0;
    p[@"hasData"] = @(s != nil);
    p[@"error"] = st.error ? (st.error.localizedDescription ?: @"同步失败") : @"";
    p[@"pinSet"] = @([CCControl hasPin]);
    p[@"signedIn"] = @([CCSession hasCredentials]);
    p[@"rawCount"] = @(d.count);
    p[@"cellCount"] = @(s.cells.count ?: ci.cellCount);
    p[@"packVoltage"] = @(ci.packVoltage);
    p[@"cellDelta"] = @(ci.allDeltaMv > 0 ? ci.allDeltaMv : ci.packDeltaMv);
    p[@"mainDelta"] = @(ci.packDeltaMv);
    p[@"outlierCount"] = @(ci.outlierCount);
    p[@"outlierText"] = S(ci.outlierText, @"无");
    p[@"stdDev"] = @(ci.stdDevMv);
    p[@"cellMax"] = @(ci.allMaxVoltage > 0 ? ci.allMaxVoltage : ci.maxVoltage);
    p[@"cellMin"] = @(ci.allMinVoltage > 0 ? ci.allMinVoltage : ci.minVoltage);
    p[@"consistency"] = @(ci.consistencyScore);
    // 车机没有直接给百公里电耗；不要用 剩余kWh ÷ 剩余电续航，表显续航波动会把结果放大到 30+。
    // Web 端会用本地 ΔSOC/Δ里程 实测覆盖；这里给 CLTC 标称参考值。
    p[@"electricPer100"] = @(18.4 / 125.0 * 100.0);
    double fuel100 = s.consumptionPer100;
    NSString *fuel100Source = @"车机表显";
    if (fuel100 <= 0 && s.fuelEstimateL > 0 && s.fuelRangeKm > 0) {
        // 车机未上报表显油耗时，用剩余油量 / 剩余油续航反推一个估算值，并明确标注。
        fuel100 = s.fuelEstimateL / (double)s.fuelRangeKm * 100.0;
        fuel100Source = @"按剩余油量 / 油续航估算";
    }
    p[@"fuelPer100"] = @(fuel100);
    p[@"fuelPer100Source"] = fuel100Source;
    p[@"fuelLow"] = @(s.fuelLowL);
    p[@"fuelHigh"] = @(s.fuelHighL);
    p[@"fuelFoot"] = [NSString stringWithFormat:@"%.0f%% × 51 L", D(d[@"remainingFuel"])];
    p[@"coolant"] = @(s.coolantTemp);
    p[@"probeCount"] = @(s.probes.count ?: s.probeDeclared);
    p[@"gear"] = @(s.gear);
    NSArray *gearNames = @[@"—", @"P", @"R", @"N", @"D", @"S", @"—", @"P"];
    p[@"gearLabel"] = gearNames[MIN(7, MAX(0, s.gear))];
    p[@"parkingBrake"] = S(s.parkingBrake, @"—");
    p[@"chargingOn"] = @(s.chargingOn);
    p[@"chargeGun"] = S(s.chargeGun, @"—");
    p[@"chargePower"] = @(s.chargePowerKw);
    p[@"chargeMinutes"] = @(s.chargeMinutes);
    p[@"chargeVolt"] = @(s.chargeVolt);
    p[@"chargeAmp"] = @(s.chargeAmp);
    p[@"chargeLimit"] = @(s.chargeLimitA);
    p[@"chargeLock"] = S(s.chargeLock, @"—");
    // 充电账本（原生侧每次刷新记一条），Web 用两端点算 SOH，不依赖全程挂后台
    {
        // 只推新增条目：第一次给全量（近 45 天），之后按时间戳增量，避免每 15 秒重复几十 KB
        static double lastLogTs = 0;
        NSArray *all = [UZChargeLog entries];
        if (all.count > 500) all = [all subarrayWithRange:NSMakeRange(all.count - 500, 500)];
        NSMutableArray *fresh = [NSMutableArray array];
        for (NSDictionary *e in all) {
            double t = [e[@"t"] doubleValue];
            if (t > lastLogTs) [fresh addObject:e];
        }
        if (all.count) lastLogTs = [[all.lastObject objectForKey:@"t"] doubleValue];
        p[@"chargeLog"] = fresh.count ? fresh : @[];
    }
    p[@"sohConfidence"] = S(s.sohConfidence, @"—");
    p[@"serviceLeft"] = @(s.serviceLeftKm);
    p[@"serviceDays"] = @(s.serviceLeftDays);
    p[@"nextService"] = @(s.nextServiceKm);
    p[@"lastUpdated"] = s ? [s freshnessDescription] : @"—";
    NSDictionary *prices = [CCAPI priceSnapshot];
    p[@"prices"] = prices;
    p[@"oilPrice"] = prices[@"oil"];
    p[@"powerPrice"] = prices[@"power"];
    if (s.cells.count) p[@"cells"] = s.cells;
    if (s.probes.count) p[@"probes"] = s.probes;
    NSString *vinTail = s.vin.length > 6 ? [s.vin substringFromIndex:s.vin.length - 6] : @"——";
    p[@"vinTail"] = vinTail;
    p[@"raw"] = d;
    NSMutableArray *rawRows = [NSMutableArray arrayWithCapacity:d.count];
    NSArray<NSString *> *keys = [d.allKeys sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *key in keys) {
        id v = d[key];
        BOOL scalar = [v isKindOfClass:NSNumber.class] || [v isKindOfClass:NSString.class];
        [rawRows addObject:@[key, RawText(v), scalar ? RawUnit(key) : @"", key]];
    }
    p[@"rawRows"] = rawRows;
    NSString *ctlNote = [CCSharedDefaults() stringForKey:@"cardeck.control.note"];
    if (ctlNote.length) {
        p[@"ctrlNote"] = ctlNote;
        // 带时间戳：Web 只弹最近 3 分钟内的动作，避免每次进 App 都把旧动作当新消息弹出来
        double at = [CCSharedDefaults() doubleForKey:@"cardeck.control.note.at"];
        if (at > 0) p[@"ctrlNoteAt"] = @(at * 1000.0);
    }

    // 灵动岛/锁屏的更新已经移到 UZStore（后台被唤醒时没有 WebView 也要能推），
    // 这里只负责给网页喂数据。

    NSData *data = [NSJSONSerialization dataWithJSONObject:p options:0 error:NULL];
    if (!data) return;
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSString *js = [NSString stringWithFormat:@"window.CarDeckBridge && window.CarDeckBridge.applyData(%@);", json];
    [self.web evaluateJavaScript:js completionHandler:nil];
}


#pragma mark - 自定义背景（相册）

- (void)pickBackgroundImage {
    UIViewController *top = self;
    while (top.presentedViewController) top = top.presentedViewController;
    UIImagePickerController *picker = [UIImagePickerController new];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.delegate = self;
    picker.allowsEditing = NO;
    [top presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey,id> *)info {
    UIImage *img = info[UIImagePickerControllerOriginalImage];
    __weak typeof(self) w = self;
    [picker dismissViewControllerAnimated:YES completion:^{
        [w pushBackgroundImage:img];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)pushBackgroundImage:(UIImage *)img {
    if (!img) return;
    // 1280 长边、0.7 质量：一张约 150–250 KB，base64 后还能塞进 localStorage
    CGFloat maxSide = 1280;
    CGSize sz = img.size;
    CGFloat scale = MIN(1, maxSide / MAX(sz.width, sz.height));
    CGSize out = CGSizeMake(round(sz.width * scale), round(sz.height * scale));
    UIGraphicsBeginImageContextWithOptions(out, YES, 1);
    [img drawInRect:CGRectMake(0, 0, out.width, out.height)];
    UIImage *small = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    NSData *data = UIImageJPEGRepresentation(small ?: img, 0.7);
    if (!data) return;
    NSString *b64 = [data base64EncodedStringWithOptions:0];
    NSString *js = [NSString stringWithFormat:@"window.CarDeckBridge && window.CarDeckBridge.pickBackgroundResult('%@');", b64];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.web evaluateJavaScript:js completionHandler:nil];
    });
}

#pragma mark - WKUIDelegate（网页 alert / confirm 走系统弹窗）

- (void)webView:(WKWebView *)webView
runJavaScriptAlertPanelWithMessage:(NSString *)message
initiatedByFrame:(WKFrameInfo *)frame
completionHandler:(void (^)(void))completionHandler {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil
                                                               message:message
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault
                                       handler:^(UIAlertAction *x) { completionHandler(); }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView
runJavaScriptConfirmPanelWithMessage:(NSString *)message
initiatedByFrame:(WKFrameInfo *)frame
completionHandler:(void (^)(BOOL))completionHandler {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil
                                                               message:message
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel
                                       handler:^(UIAlertAction *x) { completionHandler(NO); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDestructive
                                       handler:^(UIAlertAction *x) { completionHandler(YES); }]];
    [self presentViewController:a animated:YES completion:nil];
}


#pragma mark - 本地文件（文件 App 可见）

/* 把 JSON 写进 Documents/CarDeck/，文件 App「我的 iPhone → CarDeck」里能看到 */
static void CCWriteLocalJSON(NSString *name, NSData *data) {
    if (!name.length || !data.length) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *docs = [[fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
    if (!docs) return;
    NSURL *dir = [docs URLByAppendingPathComponent:@"CarDeck" isDirectory:YES];
    [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *file = [dir URLByAppendingPathComponent:name];
    [data writeToURL:file options:NSDataWritingAtomic error:nil];
}

#pragma mark - 原生桥

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    if (![message.name isEqualToString:@"cardeck"]) return;
    NSDictionary *body = [message.body isKindOfClass:NSDictionary.class] ? message.body : @{};
    NSString *type = S(body[@"type"], @"");

    if ([type isEqualToString:@"savePrices"]) {
        NSString *session = [body[@"session"] isKindOfClass:NSString.class] ? body[@"session"] : @"";
        long long seq = [body[@"seq"] respondsToSelector:@selector(longLongValue)] ? [body[@"seq"] longLongValue] : 0;
        NSString *requestID = [body[@"requestID"] isKindOfClass:NSString.class] ? body[@"requestID"] : @"";
        if (!self.priceRequests) self.priceRequests = [NSMutableDictionary dictionary];
        NSDictionary *previous = self.priceRequests[session];
        NSMutableDictionary *ack = [@{@"session":session, @"seq":@(seq), @"requestID":requestID, @"ok":@NO} mutableCopy];
        if (!session.length || session.length > 128 || !requestID.length || requestID.length > 180 || seq <= 0) {
            ack[@"error"] = @"价格请求无效";
        } else if (seq == [previous[@"seq"] longLongValue] && [requestID isEqual:previous[@"requestID"]]) {
            ack = [previous mutableCopy];
        } else if (seq <= [previous[@"seq"] longLongValue]) {
            ack[@"error"] = @"已忽略过期价格请求";
        } else {
            NSError *error = nil;
            BOOL numeric = [body[@"oil"] isKindOfClass:NSNumber.class] && [body[@"power"] isKindOfClass:NSNumber.class];
            NSDictionary *saved = numeric ? [CCAPI saveManualOilPrice:[body[@"oil"] doubleValue] powerPrice:[body[@"power"] doubleValue] error:&error] : nil;
            if (saved) { [ack addEntriesFromDictionary:saved]; ack[@"ok"] = @YES; }
            else ack[@"error"] = error.localizedDescription ?: @"价格格式无效或保存失败";
            self.priceRequests[session] = [ack copy];
        }
        NSData *json = [NSJSONSerialization dataWithJSONObject:ack options:0 error:NULL];
        if (json) {
            NSString *payload = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
            [self.web evaluateJavaScript:[NSString stringWithFormat:@"window.CarDeckPriceSaveResult && window.CarDeckPriceSaveResult(%@);", payload] completionHandler:nil];
        }
        return;
    }
    if ([type isEqualToString:@"pickBackground"]) {
        [self pickBackgroundImage];
        return;
    }
    if ([type isEqualToString:@"backdrop"]) {
        UIColor *c = WebColorFromHex(S(body[@"color"], @"#F3F0E7"));
        if (c && self.backdrop) {
            self.backdrop.backgroundColor = c;
            self.view.backgroundColor = c;
            self.web.backgroundColor = c;
            self.web.scrollView.backgroundColor = c;
        }
        return;
    }
    if ([type isEqualToString:@"liveActivityPreview"]) {
        BOOL accepted = NO;
#if CARDECK_HAS_SWIFT
        if (@available(iOS 16.2, *)) {
            accepted = [CarDeckLiveActivityBridge preview];
        }
#endif
        NSString *js = [NSString stringWithFormat:@"window.CarDeckBridge && window.CarDeckBridge.livePreviewResult && window.CarDeckBridge.livePreviewResult(%@)", accepted ? @"true" : @"false"];
        [self.web evaluateJavaScript:js completionHandler:nil];
        return;
    }
    if ([type isEqualToString:@"liveActivityStopPreview"]) {
#if CARDECK_HAS_SWIFT
        if (@available(iOS 16.2, *)) {
            [CarDeckLiveActivityBridge stopPreview];
        }
#endif
        return;
    }
    if ([type isEqualToString:@"liveActivityConfig"]) {
        NSDictionary *result = @{@"ok": @NO, @"error": @"系统实时活动需要 iOS 16.2 或更高版本"};
#if CARDECK_HAS_SWIFT
        if (@available(iOS 16.2, *)) {
            result = [CarDeckLiveActivityBridge savePreferencesWithEnabled:[body[@"enabled"] boolValue]
                                                               layoutJSON:S(body[@"layoutJSON"], @"")];
        }
#endif
        NSMutableDictionary *ack = [result mutableCopy];
        ack[@"requestId"] = S(body[@"requestId"], @"");
        NSData *ackData = [NSJSONSerialization dataWithJSONObject:ack options:0 error:NULL];
        NSString *ackJSON = ackData ? [[NSString alloc] initWithData:ackData encoding:NSUTF8StringEncoding] : @"{}";
        NSString *js = [NSString stringWithFormat:@"window.CarDeckBridge && window.CarDeckBridge.liveActivityConfigResult && window.CarDeckBridge.liveActivityConfigResult(%@)", ackJSON];
        [self.web evaluateJavaScript:js completionHandler:nil];
        [self pushData];
        return;
    }
    // 电池健康（SOH）记录落盘：充电账本 + 手动样本整份存 NSUserDefaults，
    // 冷启动时随 pushData 回推网页。file:// 域下 localStorage 可能不持久，故以原生为准。
    if ([type isEqualToString:@"controlBgOpacity"]) {
        id value = body[@"value"];
        if (CCValidControlBgOpacity(value)) {
            [[NSUserDefaults standardUserDefaults] setObject:value forKey:CCControlBgOpacityKey];
        }
        return;
    }
    if ([type isEqualToString:@"tabbarBgOpacity"]) {
        id value = body[@"value"];
        if (CCValidControlBgOpacity(value)) {
            [[NSUserDefaults standardUserDefaults] setObject:value forKey:CCTabbarBgOpacityKey];
        }
        return;
    }
    if ([type isEqualToString:@"sohStore"]) {
        NSString *json = S(body[@"json"], @"");
        if (json.length) {
            [[NSUserDefaults standardUserDefaults] setObject:json forKey:@"uz-soh-store"];
            CCWriteLocalJSON(@"soh.json", [json dataUsingEncoding:NSUTF8StringEncoding]);
        }
        return;
    }
    // v1.8.7：网页按充电能量实测出的 SOH 回传给原生，锁屏实时活动与旧原生页共用同一个值。
    if ([type isEqualToString:@"soh"]) {
        NSInteger soh = [body[@"soh"] integerValue];
        [[NSUserDefaults standardUserDefaults] setInteger:(soh > 0 ? soh : 0) forKey:@"uz-soh"];
        return;
    }
    if ([type isEqualToString:@"loginCaptcha"]) {
        __weak typeof(self) w = self;
        [CCAPI fetchLoginCaptcha:^(NSString *image, NSString *cid, NSError *error) {
            if (!w.web) return;
            if (!image.length || !cid.length) {
                NSString *js = [NSString stringWithFormat:
                    @"window.CarDeckBridge && window.CarDeckBridge.loginResult(false, %@);",
                    [w jsString:error.localizedDescription ?: @"验证码获取失败"]];
                [w.web evaluateJavaScript:js completionHandler:nil];
                return;
            }
            NSString *js = [NSString stringWithFormat:
                @"window.CarDeckBridge && window.CarDeckBridge.applyLoginCaptcha('%@', %@);",
                image, [w jsString:cid]];
            [w.web evaluateJavaScript:js completionHandler:nil];
        }];
        return;
    }
    if ([type isEqualToString:@"sendLoginSms"]) {
        __weak typeof(self) w = self;
        [CCAPI sendLoginSms:S(body[@"phone"], @"") completion:^(BOOL ok, NSString *message) {
            if (!w.web) return;
            NSString *js = [NSString stringWithFormat:
                @"window.CarDeckBridge && window.CarDeckBridge.sendSmsResult(%@, %@);",
                ok ? @"true" : @"false", [w jsString:message ?: @""]];
            [w.web evaluateJavaScript:js completionHandler:nil];
        }];
        return;
    }
    if ([type isEqualToString:@"login"]) {
        self.selfTestRequestID = nil;
        [[UZStore shared] resetAccountMemory];
        NSUInteger credentialGeneration = [CCAPI accountGeneration];
        __weak typeof(self) w = self;
        [CCAPI loginWithPhone:S(body[@"phone"], @"")
                     authCode:S(body[@"authCode"], @"")
                    captchaId:S(body[@"imageId"], @"")
                  captchaCode:S(body[@"code"], @"")
                   completion:^(BOOL ok, NSString *message) {
            if (!w.web || credentialGeneration != [CCAPI accountGeneration]) return;
            NSString *js = [NSString stringWithFormat:
                @"window.CarDeckBridge && window.CarDeckBridge.loginResult(%@, %@);",
                ok ? @"true" : @"false", [w jsString:message ?: @""]];
            [w.web evaluateJavaScript:js completionHandler:nil];
            if (ok) {
                // 登录态已经落在 CCSession，界面统一由 emitSession 决定。
                [w emitSession];
                [CCAPI fetchUserProfile:^(NSString *n, NSString *a, NSError *e) { if (w.web) [w emitSession]; }];
                [w pushData];
                __weak typeof(w) ww = w;
                void (^kick)(void) = ^{
                    if (!ww.loaded || credentialGeneration != [CCAPI accountGeneration]) return;
                    [[UZStore shared] refresh];
                    [ww pushData];
                };
                // 登录刚完成时 carId 可能还没补上，先取车辆再拉车况，避免空 carId 直接失败。
                if (![CCAPI carId].length) {
                    [CCAPI fetchMyCars:^(NSArray<NSDictionary *> *cars, NSError *carErr) { kick(); }];
                } else {
                    kick();
                }
                for (NSNumber *delay in @[@1.5, @4.0, @8.0]) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                                 (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        if (!ww.loaded || credentialGeneration != [CCAPI accountGeneration]) return;
                        [ww pushData];
                    });
                }
            } else {
                [w emitSession];
            }
        }];
        return;
    }
    if ([type isEqualToString:@"savePin"]) {
        NSString *pin = S(body[@"pin"], @"");
        BOOL ok = pin.length >= 4 && pin.length <= 8;
        if (ok) [CCControl setPinCode:pin];
        __weak typeof(self) w = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!w.web) return;
            NSString *js = [NSString stringWithFormat:
                @"window.CarDeckBridge && window.CarDeckBridge.pinSaved(%@, %@);",
                ok ? @"true" : @"false", ok ? @"" : @"控车码要 4 到 8 位数字"];
            [w.web evaluateJavaScript:js completionHandler:nil];
            if (ok) {
                [CCSession updatePinSet:YES];
                [w emitSession];
            }
            if (ok && w.loaded) [w pushData];
        });
        return;
    }
    if ([type isEqualToString:@"saveCredentials"]) {
        NSString *at = S(body[@"access"], @"");
        NSString *rt = S(body[@"refresh"], @"");
        NSString *cid = S(body[@"carId"], @"");
        NSString *pin = S(body[@"pin"], @"");
        BOOL replacing = at.length || rt.length || cid.length;
        if (replacing && ((!at.length && !rt.length) || !cid.length)) {
            [self.web evaluateJavaScript:@"window.CarDeckBridge && window.CarDeckBridge.credentialsSaved(false, '替换账户需车辆标识及access或refresh；未修改当前账户', false)" completionHandler:nil];
            return;
        }
        if (replacing) {
            self.selfTestRequestID = nil;
            // 手填替换 = 账户切换：清旧账户资料，写新会话（CCSession 会自增代数）。
            [CCAPI replaceManualAccess:at refresh:rt carId:cid];
            [[UZStore shared] resetAccountMemory];
        }
        {
            NSDictionary *rec = @{
                @"savedAt": [NSDate date].description ?: @"",
                @"carId": cid ?: @"",
                @"access": at ?: @"",
                @"refresh": rt ?: @"",
                @"pin": pin ?: @""
            };
            NSData *data = [NSJSONSerialization dataWithJSONObject:rec options:NSJSONWritingPrettyPrinted error:nil];
            CCWriteLocalJSON(@"credentials.json", data);
        }
        if (pin.length) [CCControl setPinCode:pin];
        NSUInteger credentialGeneration = [CCAPI accountGeneration];
        __weak typeof(self) w = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!w.web) return;
            NSString *summary = [NSString stringWithFormat:@"access %@ · refresh %@ · carId %@ · PIN %@",
                                 [CCAPI accessToken].length ? @"已存" : @"空",
                                 [CCAPI refreshToken].length ? @"已存" : @"空",
                                 [CCAPI carId].length ? @"已存" : @"空",
                                 pin.length ? @"已存" : @"未改"];
            NSString *js = [NSString stringWithFormat:
                @"window.CarDeckBridge && window.CarDeckBridge.credentialsSaved(true, %@, %@);",
                [w jsString:summary], replacing ? @"true" : @"false"];
            if (credentialGeneration != [CCAPI accountGeneration]) return;
            [w.web evaluateJavaScript:js completionHandler:nil];
            if (replacing) {
                [CCAPI ensureToken:^(NSString *token, NSError *error) {
                    if (credentialGeneration != [CCAPI accountGeneration] || ![cid isEqualToString:([CCAPI carId] ?: @"")]) return;
                    if (token.length && !error) [CCAPI fetchUserProfile:^(NSString *n, NSString *a, NSError *e) { if (w.web) [w emitSession]; }];
                    [[UZStore shared] refresh];
                    if (w.web) [w emitSession];
                }];
            }
            [w emitSession];
            if (w.loaded) [w pushData];
        });
        return;
    }
    // 退出登录：清 token（保留控车码与 carId），并刷新界面回到未登录态
    if ([type isEqualToString:@"logout"] || [type isEqualToString:@"clearCredentials"]) {
        self.selfTestRequestID = nil;
        [CCSession clear];          // 会话文件 + 镜像 + 钥匙串（控车码不动）
        [CCAPI clearCredentials];   // 代数自增，让在途请求与迟到快照失效
        // 手填时留下的明文凭据文件也一并删除，避免退出后还留 token。
        NSURL *docs = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory
                                                              inDomains:NSUserDomainMask] firstObject];
        if (docs) [[NSFileManager defaultManager] removeItemAtURL:[docs URLByAppendingPathComponent:@"credentials.json"] error:NULL];
        [[UZStore shared] resetAccountMemory];
        __weak typeof(self) w = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!w.web) return;
            [w emitSession];
            [w.web evaluateJavaScript:@"window.CarDeckBridge && window.CarDeckBridge.credentialsCleared ? window.CarDeckBridge.credentialsCleared(true) : 0;"
                    completionHandler:nil];
            if (w.loaded) [w pushData];
        });
        return;
    }
    if ([type isEqualToString:@"refresh"]) {
        __weak typeof(self) w = self;
        if ([CCAPI accessToken].length) [CCAPI fetchUserProfile:^(NSString *n, NSString *a, NSError *e) { if (w.web) [w emitSession]; }];
        [[UZStore shared] refresh];
        return;
    }
    if ([type isEqualToString:@"settings"]) {
        [self openSettings];
        return;
    }
    if ([type isEqualToString:@"tripDetail"]) {
        NSString *tripId = S(body[@"id"], @"");
        if (!tripId.length) return;
        UZRouteViewController *vc = [[UZRouteViewController alloc] initWithTripId:tripId
                                                                          title:S(body[@"title"], @"行程轨迹")];
        vc.modalPresentationStyle = UIModalPresentationFullScreen;
        [self presentViewController:vc animated:YES completion:nil];
        return;
    }
    if ([type isEqualToString:@"haptic"]) {
        UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [g impactOccurred];
        return;
    }
    if ([type isEqualToString:@"selftest"]) {
        NSString *rid = S(body[@"requestId"], @"");
        if (![body[@"confirmed"] boolValue] || !rid.length || rid.length > 100) return;
        self.selfTestRequestID = rid;
        [self runSelfTest];
        return;
    }
    if ([type isEqualToString:@"navigate"]) {
        [self openNavigation:body];
        return;
    }
    if ([type isEqualToString:@"command"]) {
        [self runCommand:body];
    }
}

- (void)openNavigation:(NSDictionary *)body {
    double lat = D(body[@"lat"]);
    double lng = D(body[@"lng"]);
    if (lat == 0 || lng == 0) return;
    NSString *name = S(body[@"name"], @"车辆位置");
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    NSString *encName = [name stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"车辆位置";
    NSURL *amap = [NSURL URLWithString:[NSString stringWithFormat:
        @"iosamap://path?sourceApplication=CarDeck&sid=BGVIS1&did=BGVIS2&dlat=%.6f&dlon=%.6f&dname=%@&dev=1&t=0",
        lat, lng, encName]];
    if (amap && [[UIApplication sharedApplication] canOpenURL:amap]) {
        [[UIApplication sharedApplication] openURL:amap options:@{} completionHandler:nil];
        return;
    }
    NSURL *apple = [NSURL URLWithString:[NSString stringWithFormat:
        @"https://maps.apple.com/?daddr=%.6f,%.6f&q=%@&dirflg=d", lat, lng, encName]];
    if (apple) [[UIApplication sharedApplication] openURL:apple options:@{} completionHandler:nil];
}

- (void)openSettings {
    SettingsVC *vc = [SettingsVC new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)runCommand:(NSDictionary *)body {
    NSString *code = S(body[@"code"], @"");
    NSString *label = S(body[@"label"], code);
    if (!code.length) return;
    if (![CCControl hasPin]) {
        [self sendResult:NO title:@"需要控车码" sub:@"到「我的 → 连接与凭据」设置后再试"];
        return;
    }
    NSDictionary *air = nil;
    if ([code isEqualToString:@"OpenAir"]) {
        // JS 传上来的是数字，CCControl 里会自己转字符串；这里只做范围兜底。
        // 官方口径 temperature 18–32、windPower 1–7、airModel 0–3（0 自动 1 制冷 2 通风 3 制热）。
        double t = D(body[@"temp"]);
        if (t < 18 || t > 32) t = 24;
        double fan = D(body[@"fan"]);
        if (fan < 1 || fan > 7) fan = 3;
        double mode = D(body[@"mode"]);
        if (mode < 0 || mode > 3) mode = 0;
        air = @{@"temperature": @(t), @"windPower": @(fan), @"airModel": @(mode)};
    } else if ([code isEqualToString:@"defrostControl"]) {
        double open = D(body[@"defrost"]) > 0 ? 1 : 0;
        air = @{@"openOrClose": @(open)};
    }
    [self sendResult:YES title:[NSString stringWithFormat:@"%@ · 已下发", label] sub:@"等待车机回执"];
    __weak typeof(self) w = self;
    [CCControl run:code type:code air:air completion:^(NSString *message, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                [w sendResult:NO title:@"指令失败" sub:error.localizedDescription ?: @"请稍后重试"];
            } else {
                [w sendResult:YES title:[NSString stringWithFormat:@"%@ · 已送达", label] sub:message ?: @"回执已收到"];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ [[UZStore shared] refresh]; });
            }
        });
    }];
}

- (void)runSelfTest {
    NSString *rid = self.selfTestRequestID;
    NSUInteger generation = [CCAPI accountGeneration];
    __weak typeof(self) w = self;
    [CCControl selfTestWithRequestID:rid event:^(NSDictionary *event) {
        if (!w.web || generation != [CCAPI accountGeneration] || ![w.selfTestRequestID isEqualToString:rid]) return;
        NSData *data = [NSJSONSerialization dataWithJSONObject:event options:0 error:nil];
        NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (json) [w.web evaluateJavaScript:[NSString stringWithFormat:@"window.CarDeckBridge && window.CarDeckBridge.selfTestEvent(%@);", json] completionHandler:nil];
        if ([event[@"finished"] boolValue]) w.selfTestRequestID = nil;
    }];
}

- (void)sendResult:(BOOL)ok title:(NSString *)title sub:(NSString *)sub {
    if (!self.web) return;
    NSString *js = [NSString stringWithFormat:
        @"window.CarDeckBridge && window.CarDeckBridge.commandResult(%@,%@,%@);",
        ok ? @"true" : @"false", [self jsString:title], [self jsString:sub]];
    [self.web evaluateJavaScript:js completionHandler:nil];
}

- (NSString *)jsString:(NSString *)source {
    NSString *s = source ?: @"";
    NSData *data = [NSJSONSerialization dataWithJSONObject:@[s] options:0 error:NULL];
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (json.length < 2) return @"\"\"";
    return [json substringWithRange:NSMakeRange(1, json.length - 2)];
}

@end
