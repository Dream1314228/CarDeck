#import <Foundation/Foundation.h>

/// 控车结果：message 为给人看的结论，error 非空即失败
typedef void (^CCControlResult)(NSString *message, NSError *error);

/// 远程控车链路：取一次性公钥 → RSA-OAEP-SHA256 加密 → 换 pinToken → 下发 → 轮询结果
@interface CCControl : NSObject

/// 控车码（6 位），存 Keychain
+ (NSString *)pinCode;
+ (void)setPinCode:(NSString *)pin;
+ (BOOL)hasPin;

/// 通用下发
/// @param cmd  线上值，如 LockDoor / UnLockDoor / OpenWindow / openair
/// @param type 真正下发给 TBOX 的指令名；传 car/air 这类分组名会被归一化成 cmd
/// @param air  空调参数（temperature / windPower / airModel），没有传 nil
+ (void)run:(NSString *)cmd
       type:(NSString *)type
        air:(NSDictionary *)air
 completion:(CCControlResult)done;

/// 叫醒车机：pre-wakeup + 轮询在线，最多 9 秒；回调是否已在线
+ (void)wakeUp:(void (^)(BOOL online))done;

/// 连通性自检：只跑 token → verifyCode → 公钥 → 加密 → pinToken，不下发任何指令
+ (void)selfTest:(CCControlResult)done;
/// 用户确认后调用；事件包含 requestId/step/status/message/finished/success，不含凭据。
+ (void)selfTestWithRequestID:(NSString *)requestID event:(void (^)(NSDictionary *event))event;

/// 最近一次下发用的明文（调试展示用）
+ (NSString *)lastPlaintext;
@end
