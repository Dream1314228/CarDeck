#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 后台续刷：App 进后台时争取几十秒把车况刷一次，
/// 充电时再排 BGAppRefresh / BGProcessing 定期补刷，让灵动岛不至于冻在旧数据上。
@interface UZBackgroundRefresh : NSObject

/// 启动时注册后台任务（必须在 didFinishLaunching 里调）
+ (void)registerTasks;
/// 进后台时调：申请一小段后台时间把车况刷一次并更新实时活动
+ (void)appDidEnterBackground;

@end

NS_ASSUME_NONNULL_END
