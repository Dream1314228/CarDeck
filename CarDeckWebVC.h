#import <UIKit/UIKit.h>

/// 用 v18 HTML 原稿做 UI，通过 WKWebView 负责显示，原生负责车况数据与控车下发。

@interface CarDeckWebVC : UIViewController
- (void)openLiveActivityDetails;
@end
