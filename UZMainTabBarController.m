#import "UZMainTabBarController.h"
#import "UZTheme.h"
#import "UZDesignTokens.h"
#import "UZStore.h"
#import "UZDashPage.h"
#import "UZConditionPage.h"
#import "UZControlPage.h"
#import "UZEnergyPage.h"
#import "UZMinePage.h"

@implementation UZMainTabBarController

- (instancetype)initWithStatus:(UZVehicleStatus *)status {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        UZDashPage *dash = [UZDashPage new];
        UZConditionPage *cond = [UZConditionPage new];
        UZControlPage *ctl = [UZControlPage new];
        UZEnergyPage *energy = [UZEnergyPage new];
        UZMinePage *mine = [UZMinePage new];

        self.viewControllers = @[[self wrap:dash], [self wrap:cond], [self wrap:ctl],
                                 [self wrap:energy], [self wrap:mine]];
        self.selectedIndex = 0;
        [self configureAppearance];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(configureAppearance)
                                                     name:UZThemeDidChangeNotification object:nil];
    }
    return self;
}

- (UINavigationController *)wrap:(UIViewController *)root {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    UINavigationBarAppearance *bar = [UINavigationBarAppearance new];
    [bar configureWithOpaqueBackground];
    bar.backgroundColor = [UZColorToken background];
    bar.shadowColor = UIColor.clearColor;
    bar.titleTextAttributes = @{NSForegroundColorAttributeName: [UZColorToken textPrimary],
                                NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]};
    nav.navigationBar.standardAppearance = bar;
    nav.navigationBar.scrollEdgeAppearance = bar;
    nav.navigationBar.tintColor = [UZTheme brand];
    return nav;
}

- (void)configureAppearance {
    UITabBarAppearance *ap = [UITabBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = [UZColorToken surface];
    ap.shadowColor = [UZColorToken separator];

    UIColor *sel = [UZTheme brand];
    UIColor *dim = [UZColorToken textTertiary];
    UIFont *fontN = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    UIFont *fontS = [UIFont systemFontOfSize:10 weight:UIFontWeightSemibold];
    [ap.stackedLayoutAppearance.normal setTitleTextAttributes:@{NSForegroundColorAttributeName: dim,
                                                               NSFontAttributeName: fontN}];
    [ap.stackedLayoutAppearance.selected setTitleTextAttributes:@{NSForegroundColorAttributeName: sel,
                                                                 NSFontAttributeName: fontS}];
    [ap.stackedLayoutAppearance.normal setIconColor:dim];
    [ap.stackedLayoutAppearance.selected setIconColor:sel];
    self.tabBar.standardAppearance = ap;
    self.tabBar.scrollEdgeAppearance = ap;
    self.tabBar.tintColor = sel;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
