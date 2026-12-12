#import "UZVehicleStatus.h"

NS_ASSUME_NONNULL_BEGIN

/// 把引力域接口的真实字典转成展示模型；估算口径全部走 CCEstimator，与旧页一致。
@interface UZVehicleStatus (Live)

/// data 为 car/data，loc 为 car/location，detail 为 v3/car/detail
+ (instancetype)statusFromData:(NSDictionary *)data
                      location:(nullable NSDictionary *)loc
                        online:(BOOL)online
                        detail:(nullable NSDictionary *)detail;
@end

NS_ASSUME_NONNULL_END
