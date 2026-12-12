#import "UZFieldMapVC.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"
#import "UZFieldMap.h"
#import "UZStore.h"

@implementation UZFieldMapVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"字段解释";
    UZGlassBackground(self.view);
    self.tableView.backgroundColor = UIColor.clearColor;
    self.tableView.separatorColor = [[UZColorToken separator] colorWithAlphaComponent:0.5];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self action:@selector(addTapped)];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

#pragma mark - 数据源

- (NSArray<NSString *> *)configuredFields { return [UZFieldMap shared].fields; }
- (BOOL)isAddSection:(NSInteger)s { return s == (NSInteger)[self configuredFields].count; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return [self configuredFields].count + 1; }

- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    if ([self isAddSection:s]) return @"常用字段（点一下添加映射）";
    return [self configuredFields][s];
}

- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if ([self isAddSection:s]) {
        NSMutableArray *tips = [NSMutableArray array];
        for (NSArray *pair in [UZFieldMap suggestedFields]) {
            [tips addObject:[NSString stringWithFormat:@"%@（%@）", pair[1], pair[0]]];
        }
        return [tips componentsJoinedByString:@"、"];
    }
    NSString *field = [self configuredFields][s];
    id raw = [UZStore shared].data[field];
    return raw ? [NSString stringWithFormat:@"当前接口值：%@　（改动后回到状态页即生效）", raw]
               : @"当前接口没有返回这个字段";
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    if ([self isAddSection:s]) return [UZFieldMap suggestedFields].count;
    NSString *field = [self configuredFields][s];
    return [[UZFieldMap shared] mapFor:field].count;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"fm";
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:cid];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:cid];
    c.backgroundColor = [[UZColorToken surface] colorWithAlphaComponent:0.75];
    c.textLabel.font = [UZFontToken body:14 weight:UIFontWeightMedium];
    c.detailTextLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];

    if ([self isAddSection:ip.section]) {
        NSArray *pair = [UZFieldMap suggestedFields][ip.row];
        c.textLabel.text = pair[1];
        c.detailTextLabel.text = pair[0];
        c.detailTextLabel.textColor = [UZColorToken textTertiary];
        c.accessoryType = UITableViewCellAccessoryNone;
        return c;
    }

    NSString *field = [self configuredFields][ip.section];
    NSDictionary *map = [[UZFieldMap shared] mapFor:field];
    NSArray *keys = [map.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [a compare:b options:NSNumericSearch];
    }];
    NSString *key = keys[ip.row];
    c.textLabel.text = [NSString stringWithFormat:@"%@ → %@", key, map[key]];
    NSArray *rawKeys = @[key];
    id raw = [UZStore shared].data[field];
    NSString *now = raw ? ([raw respondsToSelector:@selector(stringValue)] ? [raw stringValue] : [raw description]) : nil;
    BOOL current = now && [rawKeys containsObject:now];
    c.detailTextLabel.text = current ? @"当前值" : @"";
    c.detailTextLabel.textColor = [UZColorToken brand];
    c.accessoryType = UITableViewCellAccessoryNone;
    return c;
}

- (BOOL)tableView:(UITableView *)t canEditRowAtIndexPath:(NSIndexPath *)ip {
    return ![self isAddSection:ip.section];
}

- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style
                                          forRowAtIndexPath:(NSIndexPath *)ip {
    if (style != UITableViewCellEditingStyleDelete) return;
    NSString *field = [self configuredFields][ip.section];
    NSDictionary *map = [[UZFieldMap shared] mapFor:field];
    NSArray *keys = [map.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [a compare:b options:NSNumericSearch];
    }];
    [[UZFieldMap shared] removeField:field value:keys[ip.row]];
    [t reloadData];
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if ([self isAddSection:ip.section]) {
        NSArray *pair = [UZFieldMap suggestedFields][ip.row];
        [self promptAddForField:pair[0] title:pair[1]];
        return;
    }
    NSString *field = [self configuredFields][ip.section];
    NSDictionary *map = [[UZFieldMap shared] mapFor:field];
    NSArray *keys = [map.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [a compare:b options:NSNumericSearch];
    }];
    NSString *key = keys[ip.row];
    [self promptEditField:field value:key current:map[key]];
}

#pragma mark - 编辑

- (void)promptEditField:(NSString *)field value:(NSString *)value current:(NSString *)current {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:field
        message:[NSString stringWithFormat:@"当接口值 = %@ 时显示为：", value]
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = current; }];
    [a addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *text = a.textFields.firstObject.text;
        if (text.length) [[UZFieldMap shared] setLabel:text forField:field value:value];
        [self.tableView reloadData];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)promptAddForField:(NSString *)field title:(NSString *)title {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
        message:@"输入「原始值」和「显示为」"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"原始值，例如 7"; }];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"显示为，例如 P"; }];
    [a addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *v = a.textFields[0].text, *l = a.textFields[1].text;
        if (v.length && l.length) [[UZFieldMap shared] setLabel:l forField:field value:v];
        [self.tableView reloadData];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)addTapped {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"新增字段映射"
        message:@"字段名照抄接口里的 key（原始数据页可查）"
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"字段名，如 driverDoorLock"; }];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"原始值，如 0"; }];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"显示为，如 已锁"; }];
    [a addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *f = a.textFields[0].text, *v = a.textFields[1].text, *l = a.textFields[2].text;
        if (f.length && v.length && l.length) [[UZFieldMap shared] setLabel:l forField:f value:v];
        [self.tableView reloadData];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
