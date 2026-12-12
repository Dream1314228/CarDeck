#import "UZBackgroundRefresh.h"
#import "UZStore.h"
#import "UZVehicleStatus.h"
#import <UIKit/UIKit.h>
#import <BackgroundTasks/BackgroundTasks.h>

static NSString *const kRefreshID = @"com.dream.carddeck.refresh";
static NSString *const kProcessingID = @"com.dream.carddeck.refresh.processing";

@implementation UZBackgroundRefresh

+ (void)registerTasks {
    if (@available(iOS 13.0, *)) {
        BGTaskScheduler *sched = [BGTaskScheduler sharedScheduler];
        [sched registerForTaskWithIdentifier:kRefreshID
                                   usingQueue:nil
                                launchHandler:^(BGTask *task) {
            [self runTask:task];
        }];
        [sched registerForTaskWithIdentifier:kProcessingID
                                   usingQueue:nil
                                launchHandler:^(BGTask *task) {
            [self runTask:task];
        }];
    }
    // Earliest eligible time only; iOS does not guarantee a five-minute execution.
    [self scheduleRefresh:5 * 60];
}

+ (void)scheduleRefresh:(NSTimeInterval)after {
    if (@available(iOS 13.0, *)) {
        BGAppRefreshTaskRequest *r = [[BGAppRefreshTaskRequest alloc] initWithIdentifier:kRefreshID];
        r.earliestBeginDate = [NSDate dateWithTimeIntervalSinceNow:MAX(60, after)];
        NSError *err = nil;
        [[BGTaskScheduler sharedScheduler] submitTaskRequest:r error:&err];
        if (err) NSLog(@"[CarDeck] BGAppRefresh 排不上：%@", err.localizedDescription);
    }
}

+ (void)scheduleProcessing:(NSTimeInterval)after {
    if (@available(iOS 13.0, *)) {
        BGProcessingTaskRequest *r = [[BGProcessingTaskRequest alloc] initWithIdentifier:kProcessingID];
        r.earliestBeginDate = [NSDate dateWithTimeIntervalSinceNow:MAX(60, after)];
        r.requiresExternalPower = YES;
        r.requiresNetworkConnectivity = YES;
        NSError *err = nil;
        [[BGTaskScheduler sharedScheduler] submitTaskRequest:r error:&err];
        if (err) NSLog(@"[CarDeck] BGProcessing 排不上：%@", err.localizedDescription);
    }
}

+ (void)runTask:(BGTask *)task {
    NSObject *lock = [NSObject new];
    __block BOOL finished = NO;
    void (^finish)(BOOL) = ^(BOOL ok) {
        @synchronized (lock) {
            if (finished) return;
            finished = YES;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [task setTaskCompletedWithSuccess:ok];
        });
    };
    task.expirationHandler = ^{
        // 系统要收回时先把任务标结束，再来的一次完成回调会被 finished 挡掉
        finish(NO);
    };

    [[UZStore shared] refreshWithCompletion:^(BOOL ok) {
        UZVehicleStatus *st = [UZStore shared].status;
        if (st.chargingOn) {
            // Earliest eligible time only; iOS does not guarantee a five-minute execution.
    [self scheduleRefresh:5 * 60];
            [self scheduleProcessing:5 * 60];
        } else {
            [self scheduleRefresh:30 * 60];
        }
        finish(ok);
    }];
}

+ (void)appDidEnterBackground {
    UIApplication *app = [UIApplication sharedApplication];
    __block UIBackgroundTaskIdentifier bid = UIBackgroundTaskInvalid;
    bid = [app beginBackgroundTaskWithName:@"cardeck.refresh" expirationHandler:^{
        if (bid != UIBackgroundTaskInvalid) {
            [app endBackgroundTask:bid];
            bid = UIBackgroundTaskInvalid;
        }
    }];
    [[UZStore shared] refreshWithCompletion:^(BOOL ok) {
        if (bid != UIBackgroundTaskInvalid) {
            [app endBackgroundTask:bid];
            bid = UIBackgroundTaskInvalid;
        }
        // 挂后台前就把下一次补刷预约上；充电时再加一个插电才会跑的处理任务
        // Earliest eligible time only; iOS does not guarantee a five-minute execution.
    [self scheduleRefresh:5 * 60];
        if ([UZStore shared].status.chargingOn) [self scheduleProcessing:5 * 60];
    }];
}

@end
