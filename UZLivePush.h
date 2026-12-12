#import <Foundation/Foundation.h>

@class UZVehicleStatus;

/// 把当前车况推给灵动岛/锁屏实时活动。
/// 没充电或用户关掉开关时，桥内部会负责结束活动。
void UZPushLiveActivity(UZVehicleStatus *status);
