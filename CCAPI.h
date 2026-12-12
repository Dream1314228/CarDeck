#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSUserDefaults *CCSharedDefaults(void);

/// 引力域只读接口封装 + 凭据管理（Keychain）
@interface CCAPI : NSObject

/// 取一个可用的 access token：没过期直接用，过期/缺失先续期。
+ (void)ensureToken:(void (^)(NSString *token, NSError *error))completion;

/// 强制续期一次。
+ (void)refreshNow:(void (^)(NSString *token, NSError *error))completion;

/// 长安账户登录：获取图形验证码（返回 base64 PNG 与 captchaId）。
+ (void)fetchLoginCaptcha:(void (^)(NSString *imageB64, NSString *captchaId, NSError *error))completion;
/// 发送短信验证码（/app2/api/user/login/code，手机号必填）。
+ (void)sendLoginSms:(NSString *)phone
           completion:(void (^)(BOOL ok, NSString *message))completion;
/// 长安账户验证码登录：手机号 + 短信验证码换 token。
/// v1.18.0 起图形码是可选项（实测服务端只校验 mobile+vercode）；
/// 服务端要求时把 captchaId/captchaCode 一起传入，作为兜底。
+ (void)loginWithPhone:(NSString *)phone
              authCode:(NSString *)authCode
             captchaId:(NSString *)captchaId
           captchaCode:(NSString *)captchaCode
            completion:(void (^)(BOOL ok, NSString *message))completion;
/// 我的车辆列表（/app2/api/user/cars?type=2），用于登录后自动填 carId。
+ (void)fetchMyCars:(void (^)(NSArray<NSDictionary *> *cars, NSError *error))completion;
/// 保存凭据（access 为空表示只改 refresh/carId）。
+ (void)saveAccess:(NSString *)access refresh:(NSString *)refresh carId:(NSString *)carId;
/// 用户明确手填替换账户；不同于普通token续期，不继承旧凭据/资料。
+ (BOOL)replaceManualAccess:(NSString *)access refresh:(NSString *)refresh carId:(NSString *)carId;

+ (NSString *)accessToken;
+ (NSString *)refreshToken;
+ (NSString *)carId;
+ (NSDate *)expiryDate;
+ (BOOL)hasRefreshToken;
/// 首次启动检测：返回 YES 表示判定为重装、已清掉旧凭据
+ (BOOL)consumeFreshInstall;
/// 清空本机全部凭据（钥匙串 + defaults），换机或送人前用。
+ (void)clearCredentials;
+ (NSUInteger)accountGeneration;
/// 登录后的显示名（本机，只用于界面）
+ (NSString *)userName;
+ (void)setUserName:(NSString *)name;
/// 头像 URL（本机，只用于界面）
+ (NSString *)userAvatar;
+ (void)setUserAvatar:(NSString *)url;
/// 拉昵称与头像；接口不通不算错误，界面自行回退
+ (void)fetchUserProfile:(void (^)(NSString *nick, NSString *avatar, NSError *error))completion;

FOUNDATION_EXPORT NSString *const CCUserProfileDidUpdate;

/// 并发拉取车况、位置、在线状态。
/// 一次拉全：车况（keys=*）、位置、在线、车辆档案
/// 拉当周油价（多源尝试，失败回落到本地值）；电价无公开源，用本地设置
+ (void)fetchPrices:(void (^)(double oil, double power, NSString *source))done;
/// 单条共享记录为权威；兼容镜像旧标准域/共享域键。
+ (NSDictionary *)priceSnapshot;
+ (NSDictionary *)saveManualOilPrice:(double)oil powerPrice:(double)power error:(NSError **)error;

+ (void)fetchAll:(void (^)(NSDictionary *data, NSDictionary *loc,
                           NSDictionary *detail, BOOL online, NSError *error))completion;

+ (void)fetchWithToken:(NSString *)token
                   car:(NSString *)carId
            completion:(void (^)(NSDictionary *data,
                                 NSDictionary *loc,
                                 BOOL online,
                                 NSError *error))completion;

/// 官方行程历史：start/end 为 yyyy-MM-dd，返回已归一的行程数组。
+ (void)fetchTripHistoryFrom:(NSString *)startDate
                          to:(NSString *)endDate
                  completion:(void (^)(NSArray *trips, NSError *error))completion;

/// 单条行程轨迹：返回 historyTrackDetail 的 data（含 addressPoints）。
+ (void)fetchTripDetail:(NSString *)historyId
             completion:(void (^)(NSDictionary *detail, NSError *error))completion;

@end
