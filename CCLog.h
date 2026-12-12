#import <Foundation/Foundation.h>

/// 用车账本：每次进 App 自动记一条（电量/油量/总里程），长期算电耗、油耗、成本
@interface CCLog : NSObject

/// 自动记一笔（30 分钟内且里程没变则只刷新最新一条的数值）
+ (void)recordSoc:(double)soc oil:(double)oil odo:(double)odo;

/// 全部记录，新 → 旧
+ (NSArray<NSDictionary *> *)records;

/// 汇总：km / kwh / liters / l100 / kwh100 / cost / costPerKm / samples
+ (NSDictionary *)summary;

+ (double)elecPrice;
+ (double)fuelPrice;
+ (void)setElecPrice:(double)e fuelPrice:(double)f;

/// 电池容量（kWh），用于把电量百分比折成充放电量
+ (double)batteryKwh;

@end
