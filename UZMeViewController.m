#import "UZMeViewController.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZStore.h"
#import "UZFieldMap.h"
#import "UZFieldMapVC.h"
#import "SettingsVC.h"
#import "DataVC.h"
#import "UZBatteryViewController.h"
#import "CCControl.h"
#import "UZHealthViewController.h"

@interface UZMeViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) NSArray<NSArray *> *sections;
@end

@implementation UZMeViewController

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        self.title = @"我的";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"我的"
                                                        image:[UIImage systemImageNamed:@"person.crop.circle"]
                                                selectedImage:[UIImage systemImageNamed:@"person.crop.circle.fill"]];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UZGlassBackground(self.view);
    self.table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.table.translatesAutoresizingMaskIntoConstraints = NO;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.backgroundColor = UIColor.clearColor;
    self.table.separatorColor = [[UZColorToken separator] colorWithAlphaComponent:0.5];
    [self.view addSubview:self.table];
    UZPin(self.table, self.view, 0);

    // 自绘大标题（与其它页一致，导航栏在这页隐藏）
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 64)];
    UILabel *t = UZLabel(@"我的", [UIFont systemFontOfSize:30 weight:UIFontWeightBold], [UZColorToken textPrimary]);
    t.frame = CGRectMake(20, 16, 200, 40);
    [head addSubview:t];
    self.table.tableHeaderView = head;

    self.sections = @[
        @[@"车辆信息", @[@"车型 / VIN", @"里程与保养"]],
        @[@"数据", @[@"原始数据（241 字段）"]],
        @[@"设置", @[@"连接与凭据（含控车码）", @"字段解释自定义", @"连通性自检", @"关于"]],
    ];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    [self.table reloadData];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.navigationController setNavigationBarHidden:NO animated:NO];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return [self.sections[s][1] count];
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return self.sections[s][0];
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"me";
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:cid];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
    NSString *title = self.sections[ip.section][1][ip.row];
    c.textLabel.text = title;
    c.textLabel.font = [UZFontToken body:15 weight:UIFontWeightMedium];
    c.textLabel.textColor = [UZColorToken textPrimary];
    c.detailTextLabel.font = [UZFontToken caption:11.5];
    c.detailTextLabel.textColor = [UZColorToken textTertiary];
    c.backgroundColor = [[UZColorToken surface] colorWithAlphaComponent:0.72];
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

    UZStore *st = [UZStore shared];
    if ([title isEqualToString:@"车型 / VIN"]) {
        c.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", st.status.model ?: @"—", st.status.vin ?: @"—"];
    } else if ([title isEqualToString:@"里程与保养"]) {
        c.detailTextLabel.text = [NSString stringWithFormat:@"%ld km · 距保养 %ld km",
                                  (long)st.status.odometerKm, (long)st.status.serviceLeftKm];
    } else if ([title isEqualToString:@"字段解释自定义"]) {
        c.detailTextLabel.text = [NSString stringWithFormat:@"已配置 %lu 个字段",
                                  (unsigned long)[UZFieldMap shared].fields.count];
    } else if ([title isEqualToString:@"连接与凭据（含控车码）"]) {
        c.detailTextLabel.text = [CCControl hasPin] ? @"控车码已设置" : @"控车码未设置";
    }
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    UIViewController *vc = nil;
    NSString *title = self.sections[ip.section][1][ip.row];
    if ([title hasPrefix:@"原始数据"]) vc = [DataVC new];
    else if ([title hasPrefix:@"连接与凭据"]) vc = [SettingsVC new];
    else if ([title isEqualToString:@"字段解释自定义"]) vc = [UZFieldMapVC new];
    else if ([title isEqualToString:@"连通性自检"]) { [self selfTest]; return; }
    else if ([title isEqualToString:@"关于"]) { [self about]; return; }
    else if ([title isEqualToString:@"车型 / VIN"] || [title isEqualToString:@"里程与保养"]) { [self aboutCar]; return; }
    if (vc) [self.navigationController pushViewController:vc animated:YES];
}

- (void)selfTest {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"连通性自检"
        message:@"正在检查 token / verifyCode / 公钥 / 加密 / pinToken…" preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:a animated:YES completion:nil];
    [CCControl selfTest:^(NSString *message, NSError *error) {
        [a dismissViewControllerAnimated:YES completion:^{
            UIAlertController *r = [UIAlertController alertControllerWithTitle:@"自检结果"
                message:message ?: error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
            [r addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:r animated:YES completion:nil];
        }];
    }];
}

- (void)aboutCar {
    UZStore *st = [UZStore shared];
    NSDictionary *d = st.data;
    NSString *msg = [NSString stringWithFormat:
        @"车型：%@\nVIN：%@\n车系：%@\n总里程：%ld km\n下次保养：%ld km\n电量：%ld%%\n油量：%.1f L",
        st.status.model ?: @"—", st.status.vin ?: @"—",
        d[@"seriesCode"] ?: @"—", (long)st.status.odometerKm,
        (long)st.status.nextServiceKm, (long)st.status.soc, st.status.fuelEstimateL];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"车辆信息"
        message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)about {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"CarDeck"
        message:@"自用车况/控车客户端。协议基于引力域 3.2.0 逆向结果，仅用于本人车辆。"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
