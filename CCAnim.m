#import "CCAnim.h"

@interface CCAnimator ()
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, copy) void (^tick)(double);
@property (nonatomic) CFTimeInterval start;
@property (nonatomic) double duration;
@end

@implementation CCAnimator

+ (instancetype)startWithDuration:(double)duration onTick:(void (^)(double))tick {
    if (UIAccessibilityIsReduceMotionEnabled()) { if (tick) tick(1.0); return nil; }
    CCAnimator *a = [CCAnimator new];
    a.tick = tick;
    a.duration = MAX(0.05, duration);
    a.start = CACurrentMediaTime();
    a.link = [CADisplayLink displayLinkWithTarget:a selector:@selector(step)];
    [a.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    return a;
}

- (void)step {
    double k = (CACurrentMediaTime() - self.start) / self.duration;
    if (k >= 1) {
        if (self.tick) self.tick(1.0);
        [self.link invalidate];
        self.link = nil;
        self.tick = nil;
        return;
    }
    double e = 1 - pow(1 - k, 3);   // ease-out
    if (self.tick) self.tick(e);
}

@end
