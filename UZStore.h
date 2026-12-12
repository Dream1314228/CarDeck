#import <Foundation/Foundation.h>
#import "UZVehicleStatus.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const UZStoreDidUpdateNotification;

/// 数据仓库：拉 car/data + location + detail + 在线状态，产出展示模型并广播。
/// 各页面监听通知后重绘，不再自己发请求。
@interface UZStore : NSObject

+ (instancetype)shared;

@property (nonatomic, strong, readonly, nullable) UZVehicleStatus *status;
@property (nonatomic, copy, readonly) NSDictionary *data;
@property (nonatomic, copy, readonly) NSDictionary *loc;
@property (nonatomic, copy, readonly) NSDictionary *detail;
@property (nonatomic, assign, readonly) BOOL online;
@property (nonatomic, assign, readonly) BOOL loading;
@property (nonatomic, copy, readonly, nullable) NSError *error;
@property (nonatomic, strong, readonly, nullable) NSDate *lastFetchAt;
/// 官方历史行程（最近 30 天，已归一成 startAt/endAt/km/...）
@property (nonatomic, copy, readonly) NSArray *trips;
@property (nonatomic, strong, readonly, nullable) NSDate *tripsAt;

/// 首刷 + 前台自动刷新（充电中 15 秒，平时 30 秒）
- (void)start;
/// 立刻刷新一次（手动）
- (void)refresh;
/// 仅清当前账户内存，不删除文件；使所有在途请求失效。主线程调用。
- (void)resetAccountMemory;
/// 立刻刷新一次并在主线程回调（后台任务用）；已在刷新中会立刻回 NO
- (void)refreshWithCompletion:(nullable void (^)(BOOL ok))completion;

@end

NS_ASSUME_NONNULL_END
