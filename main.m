#import <UIKit/UIKit.h>
#import "CarDeckWebVC.h"
#import "UZStore.h"
#import "UZDesignTokens.h"
#import "UZBackgroundRefresh.h"
#import "CCAPI.h"

#pragma mark - 场景代理（iOS 26 起窗口必须由 Scene 建）

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation SceneDelegate

- (void)scene:(UIScene *)scene
willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];

    // 这套浅色设计不跟系统深色切换，锁定 Light，避免深色下搜索框/输入框变暗底黑字。
    w.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    CarDeckWebVC *root = [CarDeckWebVC new];
    w.rootViewController = root;
    w.backgroundColor = [UZColorToken background];
    self.window = w;
    [w makeKeyAndVisible];

    // 首刷 + 每 60 秒自动刷新；各页监听通知重绘。
    [[UZStore shared] start];
    for (UIOpenURLContext *context in connectionOptions.URLContexts) {
        if ([context.URL.scheme.lowercaseString isEqualToString:@"cardeck"] &&
            [context.URL.host.lowercaseString isEqualToString:@"live"]) [root openLiveActivityDetails];
    }
}

- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)URLContexts {
    for (UIOpenURLContext *context in URLContexts) {
        if ([context.URL.scheme.lowercaseString isEqualToString:@"cardeck"] &&
            [context.URL.host.lowercaseString isEqualToString:@"live"] &&
            [self.window.rootViewController isKindOfClass:CarDeckWebVC.class]) {
            [(CarDeckWebVC *)self.window.rootViewController openLiveActivityDetails];
        }
    }
}

@end

#pragma mark - 应用代理

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application
didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    // 后台任务必须在启动完成前注册，否则系统唤起 App 时既有的排程会丢
    [UZBackgroundRefresh registerTasks];
    // 重装后钥匙串还会留着旧 token，这里清一次，让用户重新登录
    [CCAPI consumeFreshInstall];
    return YES;
}

- (UISceneConfiguration *)application:(UIApplication *)application
configurationForConnectingSceneSession:(UISceneSession *)connectingSceneSession
                              options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *c = [[UISceneConfiguration alloc] initWithName:@"Default"
                                                           sessionRole:connectingSceneSession.role];
    c.delegateClass = [SceneDelegate class];
    return c;
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
