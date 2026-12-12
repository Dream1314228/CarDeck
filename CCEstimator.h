#import <Foundation/Foundation.h>

/// 自研预估：只吃 car/data 原始字段，输出可解释的推算结果
@interface CCEstimator : NSObject

/// 电池包一致性：压差、标准差、评分（0-100）
+ (NSDictionary *)batteryPack:(NSDictionary *)data;

/// 热态胎压 → 20℃ 冷态折算（kPa），返回四轮字典
+ (NSDictionary *)tires:(NSDictionary *)data;

/// 12V 电瓶健康度与可停放天数（用本地历史采样估斜率）
+ (NSDictionary *)auxBattery:(NSDictionary *)data;

/// 综合续航、能耗成本
+ (NSDictionary *)range:(NSDictionary *)data;

/// 保养倒计时（按 5000 km 周期）
+ (NSDictionary *)maintenance:(NSDictionary *)data;

/// 电池健康度 SOH（0-100 + 置信度 + 依据）
+ (NSDictionary *)batterySOH:(NSDictionary *)data;

/// 油量多源估算（升，含区间与置信度）
+ (NSDictionary *)fuel:(NSDictionary *)data;

/// 充电枪、充电功率（枪状态/电压/电流/功率/电子锁；含快充/慢充类型判定）
+ (NSDictionary *)charging:(NSDictionary *)data;

/// 车辆体检：17 项，口径同官方「车辆检测」，本地按 car/data 判定
+ (NSDictionary *)checkup:(NSDictionary *)data;

/// 出行成本（需要油价、电价）
+ (NSDictionary *)cost:(NSDictionary *)data oilPrice:(double)oilPrice powerPrice:(double)powerPrice;

/// 数据新鲜度（秒）
+ (NSInteger)freshnessSeconds:(NSDictionary *)data;

/// 记一笔 12V 采样，供斜率估算
+ (void)recordSample:(NSDictionary *)data;
+ (void)resetHistory;

@end
