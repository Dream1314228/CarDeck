//
//  UZMainTabBarController.h
//  UNI-Z 车况监测
//
//  应用主容器（Root View Controller）。
//  以 UITabBarController 承载四个功能模块：概览 / 电池 / 车况 / 数据。
//  采用依赖注入：由 AppDelegate 拉取/构造 UZVehicleStatus 后一次性注入，
//  子控制器共享同一份不可变快照，避免重复网络请求与状态不一致。
//

#import <UIKit/UIKit.h>
#import "UZVehicleStatus.h"

NS_ASSUME_NONNULL_BEGIN

@interface UZMainTabBarController : UITabBarController

- (instancetype)initWithStatus:(nullable UZVehicleStatus *)status NS_DESIGNATED_INITIALIZER;

@end

NS_ASSUME_NONNULL_END
