//
//  UZVehicleStatus.h
//  UNI-Z 车况监测
//
//  车辆状态领域模型（Domain Model）。
//  字段与车机上报协议 / 服务端 API 对齐，采用「快照（Snapshot）」语义：
//  一次拉取对应一个时间点的数据，携带数据新鲜度（lastUpdatedAt）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface UZBatteryCellInfo : NSObject
/// 单体最高/最低电压（V）
@property (nonatomic, assign) double  maxVoltage;
@property (nonatomic, assign) double  minVoltage;
/// 离群节序号（1-based）与压差（mV）
@property (nonatomic, assign) NSInteger outlierIndex;
@property (nonatomic, assign) NSInteger outlierDeltaMv;
@property (nonatomic, assign) NSInteger outlierCount;
/// 一致性评分 0-100
@property (nonatomic, assign) NSInteger consistencyScore;
/// 主体压差 / 标准差（mV）
@property (nonatomic, assign) double  packDeltaMv;
@property (nonatomic, assign) double  stdDevMv;
/// 全部单体（含离群点）的最高/最低/压差
@property (nonatomic, assign) double  allMaxVoltage;
@property (nonatomic, assign) double  allMinVoltage;
@property (nonatomic, assign) double  allDeltaMv;
@property (nonatomic, assign) NSInteger allMaxIndex;
@property (nonatomic, assign) NSInteger allMinIndex;
@property (nonatomic, assign) NSInteger cellCount;
@property (nonatomic, assign) double  packVoltage;
@property (nonatomic, copy)   NSString * _Nullable temperatureRange;
@property (nonatomic, copy)   NSString * _Nullable outlierText;
@end

@interface UZVehicleStatus : NSObject

#pragma mark - 连接与元数据
@property (nonatomic, assign) BOOL   online;              ///< 车机连接状态
@property (nonatomic, copy)   NSString *model;            ///< 车型，如 UNI-Z
@property (nonatomic, copy)   NSString *vin;              ///< 车辆识别码（17 位）
@property (nonatomic, strong) NSDate   *lastUpdatedAt;    ///< 服务端刷新时间
@property (nonatomic, strong) NSDate   *telemetryAt;      ///< 车机上报时间
@property (nonatomic, copy)   NSString *sohConfidence;    ///< SOH 置信度（高/中/低）

#pragma mark - 电量与续航
@property (nonatomic, assign) NSInteger soc;              ///< 当前电量百分比 0-100
@property (nonatomic, assign) double  remainingEnergyKWh; ///< 剩余电量 kWh
@property (nonatomic, assign) NSInteger totalRangeKm;      ///< 综合续航 km
@property (nonatomic, assign) NSInteger fuelRangeKm;       ///< 油续航 km
@property (nonatomic, assign) NSInteger electricRangeKm;   ///< 电续航 km
@property (nonatomic, assign) double  fuelEstimateL;       ///< 油量估算 L
@property (nonatomic, assign) double  fuelLowL;            ///< 油量区间下限
@property (nonatomic, assign) double  fuelHighL;           ///< 油量区间上限
@property (nonatomic, assign) double  consumptionPer100;   ///< 百公里油耗 L/100km

#pragma mark - 充电（枪 / 功率 / 电压电流）
@property (nonatomic, assign) BOOL   chargingOn;      ///< 是否正在充电（未插枪一律 NO）
@property (nonatomic, copy)   NSString *chargeGun;    ///< 充电枪状态文案
@property (nonatomic, copy)   NSString *chargeGunType;///< 枪类型：ac 慢充 / dc 快充 / both / none / unknown
@property (nonatomic, copy)   NSString *chargeGunTypeText; ///< 枪类型的人话文案
@property (nonatomic, copy)   NSString *chargeGunHint;///< 类型存疑时的说明（功率反证等）
@property (nonatomic, assign) BOOL   chargeAcIn;      ///< 交流（慢充）枪已连接
@property (nonatomic, assign) BOOL   chargeDcIn;      ///< 直流（快充）枪已连接
@property (nonatomic, assign) NSInteger chargeAcCode; ///< 交流枪原始状态码，-1 未上报
@property (nonatomic, assign) NSInteger chargeDcCode; ///< 直流枪原始状态码，-1 未上报
@property (nonatomic, assign) BOOL   chargeGunIn;     ///< 枪是否插上
@property (nonatomic, assign) double  chargePowerKw;  ///< 实时功率 kW（未插枪为 0）
@property (nonatomic, assign) double  chargePowerCarKw;///< 车机原始上报功率 kW（含残留）
@property (nonatomic, assign) double  chargeStaleKw;  ///< 未插枪时被忽略的残留功率 kW
@property (nonatomic, assign) double  chargeMaxKw;    ///< 最大充电功率 kW
@property (nonatomic, assign) double  chargeVolt;     ///< 电池包电压 V
@property (nonatomic, assign) double  chargeAmp;      ///< 充电电流 A
@property (nonatomic, assign) double  chargeAcVolt;   ///< 市电输入电压 V
@property (nonatomic, assign) double  chargeLimitA;   ///< 限流 A
@property (nonatomic, assign) NSInteger chargeMinutes;///< 预计剩余分钟
@property (nonatomic, copy)   NSString *chargeLock;   ///< 充电口锁

#pragma mark - 电池健康
@property (nonatomic, assign) NSInteger soh;               ///< 电池健康度百分比
@property (nonatomic, assign) double  sohPlatformMv;          ///< 电压平台偏差 mV
@property (nonatomic, assign) double  sohExpectV;             ///< 期望单体电压 V
@property (nonatomic, copy)   NSString *sohBasis;             ///< SOH 依据
@property (nonatomic, strong) UZBatteryCellInfo * _Nullable cellInfo;
@property (nonatomic, strong) NSArray<NSNumber *> * _Nullable cells; ///< 单体电压原始数组
@property (nonatomic, strong) NSArray<NSNumber *> * _Nullable probes; ///< 温度探针原始数组（215 为无效）
@property (nonatomic, assign) NSInteger probeDeclared;                ///< 上报的探针总数

#pragma mark - 车身状态
@property (nonatomic, assign) double  speedKmh;
@property (nonatomic, assign) NSInteger gear;
@property (nonatomic, copy)   NSString *parkingBrake;
@property (nonatomic, copy)   NSString *engineState;
@property (nonatomic, assign) double  coolantTemp;
@property (nonatomic, assign) double  cabinTemp;
@property (nonatomic, assign) double  outsideTemp;
@property (nonatomic, assign) double  acSetTemp;
@property (nonatomic, strong) NSDate * _Nullable lastIgnitionAt;

#pragma mark - 胎压（kPa，折算 20°C）
@property (nonatomic, assign) NSInteger tpFrontLeft;
@property (nonatomic, assign) NSInteger tpFrontRight;
@property (nonatomic, assign) NSInteger tpRearLeft;
@property (nonatomic, assign) NSInteger tpRearRight;
@property (nonatomic, copy)   NSString *tireVerdict;

#pragma mark - 保养
@property (nonatomic, assign) NSInteger odometerKm;
@property (nonatomic, assign) NSInteger nextServiceKm;
@property (nonatomic, assign) NSInteger serviceLeftKm;
@property (nonatomic, assign) NSInteger serviceLeftDays;

#pragma mark - 通信
@property (nonatomic, assign) NSInteger satelliteCount;
@property (nonatomic, assign) NSInteger signalDbm;

#pragma mark - 12V 电瓶
@property (nonatomic, assign) double  auxVoltage;
@property (nonatomic, assign) double  auxVoltage20;
@property (nonatomic, copy)   NSString *auxVerdict;

#pragma mark - 工厂方法

/// 由服务端 JSON 字典反序列化。键名与 API 字段一一对应；
/// 缺失字段使用默认值，保证模型永远处于可展示状态（防御性编程）。
+ (instancetype)modelWithDictionary:(NSDictionary<NSString *, id> *)dict;

/// 设计稿/Mock 数据。便于 UI 独立开发与截图测试，不依赖后端。
+ (instancetype)demoStatus;

/// 数据新鲜度描述（如「32 分钟前」），用于状态条展示。
- (NSString *)freshnessDescription;

@end

NS_ASSUME_NONNULL_END
