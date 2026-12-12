#import "UZPage.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"

@implementation UZPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UZColorToken background];
    UZGlassBackground(self.view);

    _scroll = [UIScrollView new];
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.alwaysBounceVertical = YES;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.backgroundColor = UIColor.clearColor;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scroll];

    _stack = [UIStackView new];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 12;
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_stack];

    [NSLayoutConstraint activateConstraints:@[
        [_scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [_stack.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor constant:6],
        [_stack.leadingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.leadingAnchor constant:20],
        [_stack.trailingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.trailingAnchor constant:-20],
        [_stack.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor constant:-110],
        [_stack.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor constant:-40]]];

    [self rebuild];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // 只有 Tab 根页自带大标题；被 push 进来的二级页保留系统导航栏（否则回不去）
    BOOL isRoot = self.navigationController.viewControllers.firstObject == self;
    [self.navigationController setNavigationBarHidden:isRoot animated:NO];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    BOOL isRoot = self.navigationController.viewControllers.firstObject == self;
    if (isRoot) [self.navigationController setNavigationBarHidden:NO animated:NO];
}

- (void)rebuild {}

- (void)addHeader:(NSString *)title subtitle:(NSString *)subtitle {
    UIStackView *box = [UIStackView new];
    box.axis = UILayoutConstraintAxisVertical;
    box.spacing = 2;
    box.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *t = UZLabel(title, [UIFont systemFontOfSize:30 weight:UIFontWeightBold], [UZColorToken textPrimary]);
    t.numberOfLines = 1;
    t.adjustsFontSizeToFitWidth = YES;
    t.minimumScaleFactor = 0.7;
    [box addArrangedSubview:t];
    if (subtitle.length) {
        UILabel *s = UZLabel(subtitle, [UIFont systemFontOfSize:12 weight:UIFontWeightMedium],
                             [UZColorToken textTertiary]);
        [box addArrangedSubview:s];
    }
    CGFloat headerH = subtitle.length ? 46 : 38;
    [box.heightAnchor constraintEqualToConstant:headerH].active = YES;
    [self.stack addArrangedSubview:box];
    [self.stack setCustomSpacing:14 afterView:box];
}

- (void)addGroupTitle:(NSString *)text topGap:(CGFloat)gap {
    UILabel *l = UZGroupHeader(text);
    [self.stack addArrangedSubview:l];
    [self.stack setCustomSpacing:gap afterView:l];
}

- (UIStackView *)rowOf:(NSArray<UIView *> *)views {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.alignment = UIStackViewAlignmentFill;
    row.distribution = UIStackViewDistributionFill;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [views enumerateObjectsUsingBlock:^(UIView *v, NSUInteger i, BOOL *stop) { [row addArrangedSubview:v]; }];
    // 等宽用显式约束，不依赖 fillEqually（后者在高度不确定时会退化成重叠）
    for (NSUInteger i = 1; i < views.count; i++) {
        [views[i].widthAnchor constraintEqualToAnchor:views[0].widthAnchor].active = YES;
    }
    return row;
}

@end
