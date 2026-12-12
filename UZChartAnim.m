#import "UZChartAnim.h"

void UZRevealChart(UIView *view, NSTimeInterval duration, NSTimeInterval delay) {
    if (!view || view.bounds.size.width < 1) return;
    if (UIAccessibilityIsReduceMotionEnabled()) return;

    view.maskView = nil;   // 重播时先清掉上一轮的 mask，避免两次动画打架
    UIView *mask = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, view.bounds.size.height)];
    mask.backgroundColor = UIColor.blackColor;
    view.maskView = mask;

    [UIView animateWithDuration:duration
                          delay:delay
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        mask.frame = view.bounds;
    } completion:^(BOOL finished) {
        if (finished && view.maskView == mask) view.maskView = nil;
    }];
}
