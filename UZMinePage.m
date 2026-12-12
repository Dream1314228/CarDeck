#import "UZMinePage.h"
#import "UZStore.h"
#import "UZTheme.h"
#import "UZFieldMap.h"
#import "UZFieldMapVC.h"
#import "SettingsVC.h"
#import "DataVC.h"
#import "CCControl.h"
#import "CCEstimator.h"

@interface UZMinePage () <UITableViewDelegate>
@end

@implementation UZMinePage

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    self = [super initWithNibName:n bundle:b];
    if (self) {
        UIImage *ic = [UIImage systemImageNamed:@"person.crop.circle"];
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"我的" image:ic selectedImage:ic];
    }
    return self;
}

- (void)rebuild {
    [self reset];
    UZVehicleStatus *s = [UZStore shared].status;
    [self headerTitle:@"我的" meta:@"v1.0"];
    [self profile:s];
    [self appearance];
    [self runtime:s];
    [self entries];
    UILabel *note = UZTxt(@"数据来自引力域云端，每 60 秒轮询；凭据保存在本机 Keychain，不上传。",
                          10, UIFontWeightRegular, [UZColorToken textTertiary]);
    note.numberOfLines = 0;
    [self.stack addArrangedSubview:note];
    [self.stack setCustomSpacing:0 afterView:note];
}

#pragma mark - 车辆档案

- (void)profile:(UZVehicleStatus *)s {
    UIView *panel = UZPanel();
    UIView *well = UZIconWell(@"car.fill", [UZTheme brand], 40);
    UILabel *name = UZTxt(s.model.length ? s.model : @"未连接车辆", 17, UIFontWeightSemibold, [UZColorToken textPrimary]);
    NSString *vin = @"—";
    if (s.vin.length > 6) vin = [NSString stringWithFormat:@"VIN ···%@", [s.vin substringFromIndex:s.vin.length - 6]];
    else if (s.vin.length) vin = s.vin;
    UILabel *sub = UZTxt(vin, 11, UIFontWeightRegular, [UZColorToken textTertiary]);

    UILabel *odo = UZNum(s ? [NSString stringWithFormat:@"%ld", (long)s.odometerKm] : @"—",
                         22, UIFontWeightBold, [UZColorToken textPrimary]);
    odo.textAlignment = NSTextAlignmentRight;
    UILabel *odoCap = UZTxt(@"总里程 km", 10, UIFontWeightMedium, [UZColorToken textTertiary]);
    odoCap.textAlignment = NSTextAlignmentRight;

    UIStackView *left = [UIStackView new];
    left.axis = UILayoutConstraintAxisVertical;
    left.spacing = 1;
    left.translatesAutoresizingMaskIntoConstraints = NO;
    [left addArrangedSubview:name];
    [left addArrangedSubview:sub];

    [panel addSubview:well];
    [panel addSubview:left];
    [panel addSubview:odo];
    [panel addSubview:odoCap];
    [NSLayoutConstraint activateConstraints:@[
        [well.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:14],
        [well.centerYAnchor constraintEqualToAnchor:panel.centerYAnchor],
        [left.leadingAnchor constraintEqualToAnchor:well.trailingAnchor constant:10],
        [left.centerYAnchor constraintEqualToAnchor:panel.centerYAnchor],
        [left.trailingAnchor constraintLessThanOrEqualToAnchor:odo.leadingAnchor constant:-8],
        [odo.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-14],
        [odo.topAnchor constraintEqualToAnchor:panel.centerYAnchor constant:-16],
        [odoCap.trailingAnchor constraintEqualToAnchor:odo.trailingAnchor],
        [odoCap.topAnchor constraintEqualToAnchor:odo.bottomAnchor constant:-1]]];
    [self addPanel:panel height:76];
}

#pragma mark - 主题

- (void)appearance {
    [self.stack addArrangedSubview:UZSectionHead(@"主题色", @"即时生效")];

    UIView *panel = UZPanel();
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    NSArray *presets = [UZTheme presets];
    NSString *curId = [UZTheme themeId];
    for (UZThemePreset *p in presets) {
        BOOL sel = [p.ident isEqualToString:curId];
        [row addArrangedSubview:[self swatch:p selected:sel]];
    }
    [panel addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:6],
        [row.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-6],
        [row.topAnchor constraintEqualToAnchor:panel.topAnchor constant:14],
        [row.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-12]]];
    [self addPanel:panel height:88];
}

- (UIControl *)swatch:(UZThemePreset *)p selected:(BOOL)sel {
    UIControl *c = [UIControl new];
    c.translatesAutoresizingMaskIntoConstraints = NO;
    c.tag = [[UZTheme presets] indexOfObject:p];

    UIView *ring = [UIView new];
    ring.translatesAutoresizingMaskIntoConstraints = NO;
    ring.layer.cornerRadius = 18;
    ring.layer.borderWidth = sel ? 2 : 0;
    ring.layer.borderColor = [p.color colorWithAlphaComponent:0.30].CGColor;
    ring.backgroundColor = UIColor.clearColor;

    UIView *dot = [[UIView alloc] initWithFrame:CGRectZero];
    dot.translatesAutoresizingMaskIntoConstraints = NO;
    dot.backgroundColor = p.color;
    dot.layer.cornerRadius = 13;
    dot.userInteractionEnabled = NO;
    if (sel) {
        UIImageView *check = UZSymbol(@"checkmark", UIColor.whiteColor, 12);
        [dot addSubview:check];
        [NSLayoutConstraint activateConstraints:@[
            [check.centerXAnchor constraintEqualToAnchor:dot.centerXAnchor],
            [check.centerYAnchor constraintEqualToAnchor:dot.centerYAnchor]]];
    }

    UILabel *name = UZTxt(p.name, 10, sel ? UIFontWeightSemibold : UIFontWeightRegular,
                          sel ? [UZColorToken textPrimary] : [UZColorToken textTertiary]);
    name.textAlignment = NSTextAlignmentCenter;

    [ring addSubview:dot];
    [c addSubview:ring];
    [c addSubview:name];
    [NSLayoutConstraint activateConstraints:@[
        [ring.topAnchor constraintEqualToAnchor:c.topAnchor],
        [ring.centerXAnchor constraintEqualToAnchor:c.centerXAnchor],
        [ring.widthAnchor constraintEqualToConstant:36],
        [ring.heightAnchor constraintEqualToConstant:36],
        [dot.centerXAnchor constraintEqualToAnchor:ring.centerXAnchor],
        [dot.centerYAnchor constraintEqualToAnchor:ring.centerYAnchor],
        [dot.widthAnchor constraintEqualToConstant:26],
        [dot.heightAnchor constraintEqualToConstant:26],
        [name.topAnchor constraintEqualToAnchor:ring.bottomAnchor constant:5],
        [name.leadingAnchor constraintEqualToAnchor:c.leadingAnchor],
        [name.trailingAnchor constraintEqualToAnchor:c.trailingAnchor]]];
    [c addTarget:self action:@selector(swatchTapped:) forControlEvents:UIControlEventTouchUpInside];
    return c;
}

- (void)swatchTapped:(UIControl *)c {
    NSArray *presets = [UZTheme presets];
    if (c.tag < 0 || c.tag >= (NSInteger)presets.count) return;
    UISelectionFeedbackGenerator *g = [UISelectionFeedbackGenerator new];
    [g selectionChanged];
    [UZTheme select:((UZThemePreset *)presets[c.tag]).ident];
}

#pragma mark - 运行状态

- (void)runtime:(UZVehicleStatus *)s {
    NSInteger sec = [CCEstimator freshnessSeconds:[UZStore shared].data];
    NSString *fresh = sec < 0 ? @"—" : (sec < 60 ? @"刚刚" : [NSString stringWithFormat:@"%ld 分钟前", (long)(sec / 60)]);
    NSArray *items = @[
        [UZStat key:@"车机" value:([UZStore shared].online ? @"在线" : @"离线") unit:nil
               foot:(s ? [NSString stringWithFormat:@"信号 %ld dBm", (long)s.signalDbm] : nil)
               tint:([UZStore shared].online ? [UZColorToken ok] : [UZColorToken warn])],
        [UZStat key:@"轮询" value:@"60" unit:@"秒" foot:@"后台前台一致" tint:[UZColorToken textPrimary]],
        [UZStat key:@"数据" value:fresh unit:nil foot:@"GPS 时间" tint:[UZColorToken textPrimary]]];
    [self.stack addArrangedSubview:UZSectionHead(@"运行状态", nil)];
    [self addPanel:UZStatGrid(items, 3, 62) height:62];
}

#pragma mark - 设置入口

- (void)entries {
    UZStore *st = [UZStore shared];
    NSArray *defs = @[
        @[@"key.fill", @"连接与凭据", [CCControl hasPin] ? @"控车码已设置" : @"控车码未设置"],
        @[@"textformat.abc", @"字段解释自定义",
          [NSString stringWithFormat:@"%lu 个字段", (unsigned long)[UZFieldMap shared].fields.count]],
        @[@"waveform.path.ecg", @"连通性自检", @"不下发指令"],
        @[@"list.bullet.rectangle", @"原始数据", @"241 字段"],
        @[@"info.circle", @"关于", @"v1.0"]];
    (void)st;

    UIView *panel = UZPanel();
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 0;
    col.translatesAutoresizingMaskIntoConstraints = NO;

    for (NSUInteger i = 0; i < defs.count; i++) {
        if (i > 0) {
            UIView *wrap = [UIView new];
            wrap.translatesAutoresizingMaskIntoConstraints = NO;
            UIView *h = UZHairline();
            [wrap addSubview:h];
            [NSLayoutConstraint activateConstraints:@[
                [h.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:14],
                [h.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
                [h.topAnchor constraintEqualToAnchor:wrap.topAnchor],
                [h.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
                [wrap.heightAnchor constraintEqualToConstant:0.5]]];
            [col addArrangedSubview:wrap];
        }
        [col addArrangedSubview:[self entryRow:defs[i] index:i]];
    }
    [panel addSubview:col];
    [NSLayoutConstraint activateConstraints:@[
        [col.topAnchor constraintEqualToAnchor:panel.topAnchor],
        [col.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor],
        [col.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor],
        [col.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor]]];
    [self addPanel:panel height:defs.count * 46 + (defs.count - 1) * 0.5];
}

- (UIControl *)entryRow:(NSArray *)def index:(NSInteger)idx {
    UIControl *row = [UIControl new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.tag = idx;

    UIImageView *ic = UZSymbol(def[0], [UZColorToken textSecondary], 16);
    UILabel *title = UZTxt(def[1], 14, UIFontWeightRegular, [UZColorToken textPrimary]);
    UILabel *detail = UZTxt(def[2], 11, UIFontWeightRegular, [UZColorToken textTertiary]);
    detail.textAlignment = NSTextAlignmentRight;
    UIImageView *chev = UZSymbol(@"chevron.right", [UZColorToken textTertiary], 11);

    [row addSubview:ic];
    [row addSubview:title];
    [row addSubview:detail];
    [row addSubview:chev];
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:46],
        [ic.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:14],
        [ic.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [title.leadingAnchor constraintEqualToAnchor:ic.trailingAnchor constant:10],
        [title.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [detail.trailingAnchor constraintEqualToAnchor:chev.leadingAnchor constant:-6],
        [detail.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [detail.leadingAnchor constraintGreaterThanOrEqualToAnchor:title.trailingAnchor constant:6],
        [chev.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-14],
        [chev.centerYAnchor constraintEqualToAnchor:row.centerYAnchor]]];
    [row addTarget:self action:@selector(entryTapped:) forControlEvents:UIControlEventTouchUpInside];
    return row;
}

- (void)entryTapped:(UIControl *)row {
    switch (row.tag) {
        case 0: [self.navigationController pushViewController:[SettingsVC new] animated:YES]; break;
        case 1: [self.navigationController pushViewController:[UZFieldMapVC new] animated:YES]; break;
        case 2: [self selfTest]; break;
        case 3: [self.navigationController pushViewController:[DataVC new] animated:YES]; break;
        default: [self about]; break;
    }
}

- (void)selfTest {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"连通性自检"
        message:@"检查 token / verifyCode / 公钥 / 加密 / pinToken…" preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:a animated:YES completion:nil];
    __weak typeof(self) w = self;
    [CCControl selfTest:^(NSString *message, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [a dismissViewControllerAnimated:YES completion:^{
                UIAlertController *r = [UIAlertController alertControllerWithTitle:@"自检结果"
                    message:(message ?: error.localizedDescription) preferredStyle:UIAlertControllerStyleAlert];
                [r addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
                [w presentViewController:r animated:YES completion:nil];
            }];
        });
    }];
}

- (void)about {
    UZStore *st = [UZStore shared];
    NSString *msg = [NSString stringWithFormat:@"自用车况 / 远程控车客户端。\n车型 %@\nVIN %@\n数据源：引力域云端，60 秒轮询\n仅用于本人车辆。",
                     st.status.model ?: @"—", st.status.vin ?: @"—"];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"关于 CarDeck"
        message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
