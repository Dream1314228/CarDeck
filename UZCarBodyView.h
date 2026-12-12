#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 俯视车身示意图：四门开合、四窗开度、前后盖、天窗、门锁。
/// 门序：左前 / 右前 / 左后 / 右后（车头朝上，左即画面左）。
@interface UZCarBodyView : UIView

@property (nonatomic, copy) NSArray<NSNumber *> *doors;    ///< 4 个 BOOL
@property (nonatomic, copy) NSArray<NSNumber *> *windows;  ///< 4 个 0–1 开度
@property (nonatomic, assign) BOOL trunkOpen;
@property (nonatomic, assign) BOOL hoodOpen;
@property (nonatomic, assign) BOOL sunroofOpen;
@property (nonatomic, assign) BOOL locked;

@end

NS_ASSUME_NONNULL_END
