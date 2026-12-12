#import <Foundation/Foundation.h>
@class UZVehicleStatus;

/// 充电账本：每次 App/后台唤醒只记一条快照（时间、SOC、功率、是否在充、车端充电起止），
/// 不要求全程挂后台。Web 侧按快照两端点算能量，再折成 SOH。
@interface UZChargeLog : NSObject

+ (void)recordWithData:(NSDictionary *)data status:(UZVehicleStatus *)st;
+ (NSArray<NSDictionary *> *)entries;      // 最近 45 天
+ (void)clear;

@end
