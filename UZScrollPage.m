#import "UZScrollPage.h"
#import "UZStore.h"
#import "UZWidgets.h"
#import "UZDesignTokens.h"
#import "UZChartAnim.h"

@implementation UZScrollPage {
    NSMutableArray<UIView *> *_animatables;   // 已登记的图表
    NSMutableSet<UIView *> *_played;          // 本轮已播过的（切页时清空）
}

- (instancetype)initWithNibName:(NSString *)name bundle:(NSBundle *)bundle {
    self = [super initWithNibName:name bundle:bundle];
    if (self) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(storeDidUpdate)
                                                     name:UZStoreDidUpdateNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UZColorToken background];

    _scrollView = [UIScrollView new];
    _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.delegate = self;
    _animatables = [NSMutableArray array];
    _played = [NSMutableSet set];
    UIRefreshControl *refresh = [UIRefreshControl new];
    refresh.tintColor = [UZColorToken textTertiary];
    [refresh addTarget:self action:@selector(pullToRefresh) forControlEvents:UIControlEventValueChanged];
    _scrollView.refreshControl = refresh;
    [self.view addSubview:_scrollView];

    _stack = UZVStack(UZSpacing3);
    [_scrollView addSubview:_stack];

    [NSLayoutConstraint activateConstraints:@[
        [_scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scrollView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],

        [_stack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:UZSpacing4],
        [_stack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:UZSpacing4],
        [_stack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-UZSpacing4],
        [_stack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-UZSpacing8],
        [_stack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-2 * UZSpacing4],
    ]];

    [self rebuild];
}

- (UZVehicleStatus *)status {
    UZVehicleStatus *live = [UZStore shared].status;
    return live ?: _fallbackStatus;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // 每次切回本页都重播一遍：卡片上浮 + 图表扫出。
    [_played removeAllObjects];
    [self playEntranceAnimation];
    [self playChartsIfVisible];
}

- (void)registerAnimatable:(UIView *)view {
    if (!view) return;
    if (!_animatables) _animatables = [NSMutableArray array];
    if (!_played) _played = [NSMutableSet set];
    if (![_animatables containsObject:view]) [_animatables addObject:view];
    // 视图刚建好还没进布局，下一个 runloop 再判断可见性
    dispatch_async(dispatch_get_main_queue(), ^{ [self playChartsIfVisible]; });
}

- (void)playChartsIfVisible {
    if (!_scrollView || !_animatables.count) return;
    // 清掉已经被重建移除的旧引用
    NSMutableArray *alive = [NSMutableArray array];
    for (UIView *v in _animatables) {
        if (v.superview) [alive addObject:v];
    }
    _animatables = alive;

    CGRect visible = CGRectMake(0, _scrollView.contentOffset.y,
                                _scrollView.bounds.size.width, _scrollView.bounds.size.height);
    visible = CGRectInset(visible, 0, 24);   // 边缘留一点余量，别刚露 1px 就播
    for (UIView *v in _animatables) {
        if ([_played containsObject:v]) continue;
        if (!v.window) continue;
        CGRect r = [v convertRect:v.bounds toView:_scrollView];
        if (CGRectIntersectsRect(r, visible)) {
            [_played addObject:v];
            UZRevealChart(v, 1.05, 0);
        }
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self playChartsIfVisible];
}

- (void)storeDidUpdate {
    if (!self.isViewLoaded) return;
    [self rebuild];
    [self playEntranceAnimation];
}

- (void)rebuild { /* 子类实现 */ }

- (void)pullToRefresh {
    [[UZStore shared] refresh];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [self.scrollView.refreshControl endRefreshing]; });
}

- (void)addEmptyCardWithText:(NSString *)text {
    UIView *card = UZCard();
    UIStackView *inner = UZVStack(UZSpacing2);
    [card addSubview:inner];
    UZPin(inner, card, UZSpacing4);
    [inner addArrangedSubview:UZLabel(text, [UZFontToken body:14 weight:UIFontWeightRegular],
                                     [UZColorToken textSecondary])];
    [inner addArrangedSubview:UZNote(@"下拉刷新或等 60 秒自动重试；仍为空就去「设置」检查登录态。")];
    [_stack addArrangedSubview:card];
}

- (void)playEntranceAnimation {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    NSInteger i = 0;
    for (UIView *v in self.stack.arrangedSubviews) {
        v.alpha = 0;
        v.transform = CGAffineTransformMakeTranslation(0, 8);
        [UIView animateWithDuration:0.5
                              delay:0.055 * i
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            v.alpha = 1;
            v.transform = CGAffineTransformIdentity;
        } completion:nil];
        i++;
    }
}

@end
