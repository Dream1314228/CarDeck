#import "UZStore.h"
#import "UZVehicleStatus+Live.h"
#import "CCAPI.h"
#import "CCEstimator.h"
#import "UZLivePush.h"
#import "UZBackgroundRefresh.h"
#import "UZChargeLog.h"
#import <UIKit/UIKit.h>
#if __has_include("CarDeck-Swift.h")
#import "CarDeck-Swift.h"
#endif

NSString *const UZStoreDidUpdateNotification = @"UZStoreDidUpdateNotification";

static void UZWriteWidgetSnapshot(UZVehicleStatus *s, NSDictionary *data, BOOL online) {
    if (!s) return;
#if __has_include("CarDeck-Swift.h")
    [CarDeckTelemetryBridge writeWithData:data online:online vehicleName:(s.model.length ? s.model : @"未获取")];
#endif
}

@implementation UZStore {
    NSTimer *_timer;
    BOOL _tripsLoading;
    BOOL _started;
    NSUInteger _memoryEpoch;
    NSUInteger _accountGeneration;
    NSString *_accountCar;
    NSString *_refreshRequest;
    NSString *_tripRequest;
}

+ (instancetype)shared {
    static UZStore *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [UZStore new]; });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _data = @{};
        _loc = @{};
        _detail = @{};
        _lastFetchAt = nil;
        _trips = @[];
        _accountGeneration = [CCAPI accountGeneration];
        _accountCar = [CCAPI carId] ?: @"";
    }
    return self;
}

- (void)start {
    if (_started) { [self refresh]; return; }
    _started = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appDidEnterBackground)
                                                 name:UIApplicationDidEnterBackgroundNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appDidBecomeActive)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    [self refresh];
    [self adjustTimer];
}

- (void)appDidEnterBackground {
    // 进程马上要被挂起，先申请几十秒把车况刷一次，再让系统排后台补刷
    [UZBackgroundRefresh appDidEnterBackground];
}

- (void)appDidBecomeActive {
    [self adjustTimer];
    if (!_lastFetchAt || [[NSDate date] timeIntervalSinceDate:_lastFetchAt] > 15) [self refresh];
}

- (void)adjustTimer {
    // 充电时 15 秒一刷，灵动岛/锁屏的数字才跟得上；平时 30 秒够用
    NSTimeInterval want = (_status.chargingOn ? 15.0 : 30.0);
    if (_timer && fabs(_timer.timeInterval - want) < 0.5) return;
    [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:want
                                              target:self
                                            selector:@selector(tick)
                                            userInfo:nil
                                             repeats:YES];
    _timer.tolerance = MIN(4, want / 3);
}

- (void)tick { [self refresh]; }

- (void)refresh { [self refreshWithCompletion:nil]; }

- (void)resetAccountMemory {
    NSAssert(NSThread.isMainThread, @"Account memory reset must run on main");
    _memoryEpoch++;
    _accountGeneration = [CCAPI accountGeneration];
    _accountCar = [CCAPI carId] ?: @"";
    _refreshRequest = nil; _tripRequest = nil;
    _loading = NO; _tripsLoading = NO;
#if __has_include("CarDeck-Swift.h")
    if (@available(iOS 16.2, *)) [CarDeckLiveActivityBridge invalidateAccount];
#endif
    _status = nil; _data = @{}; _loc = @{}; _detail = @{};
    _online = NO; _error = nil; _lastFetchAt = nil;
    _trips = @[]; _tripsAt = nil;
    [[NSNotificationCenter defaultCenter] postNotificationName:UZStoreDidUpdateNotification object:self];
}

- (void)syncAccountIdentity {
    if (_accountGeneration != [CCAPI accountGeneration] || ![_accountCar isEqualToString:([CCAPI carId] ?: @"")]) [self resetAccountMemory];
}

- (void)refreshWithCompletion:(void (^)(BOOL))completion {
    [self syncAccountIdentity];
    if (_loading) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
        return;
    }
    _loading = YES;
    NSUInteger epoch = _memoryEpoch, generation = [CCAPI accountGeneration];
    NSString *car = [CCAPI carId] ?: @"";
    NSString *request = NSUUID.UUID.UUIDString; _refreshRequest = request;
    __weak typeof(self) weakSelf = self;
    [CCAPI fetchAll:^(NSDictionary *data, NSDictionary *loc,
                      NSDictionary *detail, BOOL online, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self_ = weakSelf;
            if (!self_) {
                if (completion) completion(NO);
                return;
            }
            if (epoch != self_->_memoryEpoch || generation != [CCAPI accountGeneration] || ![car isEqualToString:([CCAPI carId] ?: @"")] || ![self_->_refreshRequest isEqualToString:request]) { if (completion) completion(NO); return; }
            self_->_loading = NO;
            self_->_refreshRequest = nil;
            self_->_error = error;
            BOOL ok = NO;
            if ([data isKindOfClass:NSDictionary.class] && data.count) {
                self_->_data = [data copy];
                self_->_loc = [loc isKindOfClass:NSDictionary.class] ? [loc copy] : @{};
                self_->_detail = [detail isKindOfClass:NSDictionary.class] ? [detail copy] : @{};
                self_->_online = online;
                self_->_status = [UZVehicleStatus statusFromData:data
                                                        location:loc
                                                          online:online
                                                          detail:detail];
                self_->_lastFetchAt = [NSDate date];
                // Recheck immediately before writes/notifications of the current-account snapshot.
                if (generation != [CCAPI accountGeneration] || ![car isEqualToString:([CCAPI carId] ?: @"")]) { if (completion) completion(NO); return; }
                UZWriteWidgetSnapshot(self_->_status, data, online);
                // 充电账本：前台/后台每次拿到 car/data 只记一条快照，不要求全程挂着
                [UZChargeLog recordWithData:data status:self_->_status];
                [CCEstimator recordSample:data];
                [self_ refreshTripsIfNeeded];
                // 灵动岛更新放在仓储层：App 在后台被补刷时没有 WebView，也得能推。
                UZPushLiveActivity(self_->_status);
                ok = YES;
            }
            [self_ adjustTimer];
            [[NSNotificationCenter defaultCenter] postNotificationName:UZStoreDidUpdateNotification
                                                                object:self_];
            if (completion) completion(ok);
        });
    }];
}

- (void)dealloc {
    [_timer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)refreshTripsIfNeeded {
    [self syncAccountIdentity];
    NSString *car = [CCAPI carId] ?: @"";
    NSUInteger generation = [CCAPI accountGeneration], epoch = _memoryEpoch;
    if (!car.length || (![CCAPI accessToken].length && ![CCAPI hasRefreshToken])) return;
    if (_tripsLoading) return;
    if (_tripsAt && [[NSDate date] timeIntervalSinceDate:_tripsAt] < 300) return;
    _tripsLoading = YES;
    NSString *request = NSUUID.UUID.UUIDString; _tripRequest = request;
    NSDateFormatter *df = [NSDateFormatter new];
    df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    df.timeZone = [NSTimeZone localTimeZone];
    df.dateFormat = @"yyyy-MM-dd";
    NSDate *now = [NSDate date];
    NSDate *start = [now dateByAddingTimeInterval:-29 * 86400];
    NSString *from = [df stringFromDate:start], *to = [df stringFromDate:now];
    __weak typeof(self) w = self;
    [CCAPI fetchTripHistoryFrom:from to:to completion:^(NSArray *trips, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) s = w;
            if (!s) return;
            if (epoch != s->_memoryEpoch || generation != [CCAPI accountGeneration] || ![car isEqualToString:([CCAPI carId] ?: @"")] || ![s->_tripRequest isEqualToString:request]) return;
            s->_tripsLoading = NO;
            s->_tripRequest = nil;
            if (!error && [trips isKindOfClass:NSArray.class]) {
                s->_trips = [trips copy];
                s->_tripsAt = [NSDate date];
                [[NSNotificationCenter defaultCenter] postNotificationName:UZStoreDidUpdateNotification object:s];
            }
        });
    }];
}


@end
