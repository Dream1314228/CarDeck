#import "UZVehicleInfoPage.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZStore.h"

@implementation UZVehicleInfoPage

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        self.pageTitle = @"车辆信息";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"车辆"
                                                        image:[UIImage systemImageNamed:@"car.side"]
                                                selectedImage:[UIImage systemImageNamed:@"car.side.fill"]];
    }
    return self;
}

- (void)rebuild {
    [super rebuild];
    NSDictionary *d = [UZStore shared].data;
    NSDictionary *detail = [UZStore shared].detail;
    if (!d.count) return;

    NSArray *rows = @[
        @[@"车型", detail[@"carName"] ?: @"—"],
        @[@"车系", detail[@"seriesName"] ?: d[@"seriesCode"] ?: @"—"],
        @[@"VIN", d[@"vin"] ?: @"—"],
        @[@"整车编码", d[@"carConfCode"] ?: @"—"],
        @[@"燃油标号", detail[@"oilType"] ?: @"—"],
        @[@"协议版本", d[@"protocolVer"] ?: @"—"],
    ];
    UIView *card = UZGlass();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 10;
    col.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSArray *r in rows) {
        UIStackView *line = [UIStackView new];
        line.axis = UILayoutConstraintAxisHorizontal;
        line.spacing = 8;
        line.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *k = UZLabel(r[0], [UIFont systemFontOfSize:13.5], [UZColorToken textSecondary]);
        UILabel *v = UZLabel(r[1], [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium],
                             [UZColorToken textPrimary]);
        v.textAlignment = NSTextAlignmentRight;
        v.numberOfLines = 1;
        v.adjustsFontSizeToFitWidth = YES;
        v.minimumScaleFactor = 0.7;
        UIView *sp = [UIView new];
        [sp setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        [line addArrangedSubview:k];
        [line addArrangedSubview:sp];
        [line addArrangedSubview:v];
        [col addArrangedSubview:line];
    }
    [card.heightAnchor constraintEqualToConstant:rows.count * 22 + 32].active = YES;
    UZPin(col, card, 16);

    // 插在大标题之后
    [self.stack insertArrangedSubview:card atIndex:1];
    [self.stack setCustomSpacing:12 afterView:card];
}

@end
