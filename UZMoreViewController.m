#import "UZMoreViewController.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZBatteryViewController.h"
#import "DataVC.h"
#import "SettingsVC.h"

@interface UZMoreViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *table;
@end

@implementation UZMoreViewController

- (instancetype)initWithNibName:(NSString *)name bundle:(NSBundle *)bundle {
    self = [super initWithNibName:name bundle:bundle];
    if (self) {
        self.title = @"更多";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"更多"
                                                        image:[UIImage systemImageNamed:@"ellipsis.circle"]
                                                selectedImage:[UIImage systemImageNamed:@"ellipsis.circle.fill"]];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UZColorToken background];
    self.table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.table.translatesAutoresizingMaskIntoConstraints = NO;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.backgroundColor = [UZColorToken background];
    [self.view addSubview:self.table];
    UZPin(self.table, self.view, 0);
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return 3; }

- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return @"车辆数据与设置"; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"more";
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:cid];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
    NSArray *titles = @[@"电池详情", @"原始数据", @"连接与凭据"];
    NSArray *subs = @[@"单体电压、温度探针、健康度", @"接口返回的全部 241 个字段", @"token、控车码、服务地址"];
    NSArray *icons = @[@"battery.100", @"list.bullet.rectangle", @"gearshape"];
    c.textLabel.text = titles[ip.row];
    c.textLabel.font = [UZFontToken body:15 weight:UIFontWeightMedium];
    c.textLabel.textColor = [UZColorToken textPrimary];
    c.detailTextLabel.text = subs[ip.row];
    c.detailTextLabel.font = [UZFontToken caption:12];
    c.detailTextLabel.textColor = [UZColorToken textTertiary];
    c.imageView.image = [UIImage systemImageNamed:icons[ip.row]];
    c.imageView.tintColor = [UZColorToken brand];
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    c.backgroundColor = [UZColorToken surface];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    UIViewController *vc = nil;
    if (ip.row == 0) vc = [UZBatteryViewController new];
    else if (ip.row == 1) vc = [DataVC new];
    else vc = [SettingsVC new];
    if (vc) [self.navigationController pushViewController:vc animated:YES];
}

@end
