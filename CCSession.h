#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 会话变更通知（内存之外的地方想知道「登录态变了」时用）
FOUNDATION_EXPORT NSString *const CCSessionDidChangeNotification;

/// 唯一的会话读写入口。落盘位置：应用沙盒 Documents/session.json。
/// 读取顺序：文件优先；文件缺失或不完整时回退钥匙串 / NSUserDefaults 镜像，并回写文件。
/// 本类**不调用 CCAPI**（CCAPI 反过来读本类），避免递归。
@interface CCSession : NSObject

/// 当前会话。键：access / refresh / carId / userName / userAvatar / model / licensePlate / pinSet / expiry。
/// 缺失的字符串统一为空字符串，不返回 nil。
+ (NSDictionary<NSString *, id> *)current;

/// 刷新凭据（登录成功、token 续期、手填替换）。
+ (void)updateAccess:(nullable NSString *)access
             refresh:(nullable NSString *)refresh
               carId:(nullable NSString *)carId;

/// 只更新资料字段；传 nil 表示不改。型号/车牌由车况刷新时回写。
+ (void)updateProfileName:(nullable NSString *)name
                   avatar:(nullable NSString *)avatar
                    model:(nullable NSString *)model
                    plate:(nullable NSString *)plate;

/// 记录控车码是否已设置（只存布尔，不存控车码本身）。
+ (void)updatePinSet:(BOOL)pinSet;

/// 清会话：删文件、清镜像、清钥匙串里的凭据与资料。**不动控车码**。
+ (void)clear;

/// 是否本机存有凭据（access 或 refresh 任一非空）。
+ (BOOL)hasCredentials;

/// 账户代数：退出登录、切换账户时自增；用于丢弃迟到的旧快照。
+ (NSUInteger)generation;

/// session.json 的绝对路径（诊断用）。
+ (NSString *)filePath;

@end

NS_ASSUME_NONNULL_END
