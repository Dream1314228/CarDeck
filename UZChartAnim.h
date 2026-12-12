#import <UIKit/UIKit.h>

/// 图表揭示动画：从左到右扫出（mask），时长按调用方给。会取消上一次未完成的动画。
void UZRevealChart(UIView *view, NSTimeInterval duration, NSTimeInterval delay);
