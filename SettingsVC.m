#import "SettingsVC.h"
#import "UZDesignTokens.h"
#import "CCAPI.h"
#import "CCControl.h"

static UIColor *Hex(NSString *h) {
    unsigned int v = 0;
    [[NSScanner scannerWithString:[h stringByReplacingOccurrencesOfString:@"#" withString:@""]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0 alpha:1];
}

@interface SettingsVC () <UITextFieldDelegate>
@property (nonatomic, strong) UITextField *tfAccess;
@property (nonatomic, strong) UITextField *tfRefresh;
@property (nonatomic, strong) UITextField *tfCar;
@property (nonatomic, strong) UITextField *tfPin;
@property (nonatomic, strong) UITextField *tfOil;
@property (nonatomic, strong) UITextField *tfPower;
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UIButton *renew;
@property (nonatomic, strong) UIButton *reveal;
@property (nonatomic) BOOL busy;
- (void)revealTapped;
- (void)resetCredentialFields;
@end

@implementation SettingsVC

- (void)viewDidLoad {
    [super viewDidLoad];
    UIColor *bg = [UZColorToken background], *card = [UZColorToken surface];
    UIColor *line = [UZColorToken separator], *text = [UZColorToken textPrimary];
    UIColor *dim = [UZColorToken textSecondary], *accent = [UZColorToken brand];

    self.view.backgroundColor = bg;
    self.title = @"凭据";
    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"关闭" style:UIBarButtonItemStylePlain target:self action:@selector(close)];

    UIScrollView *sc = [UIScrollView new];
    sc.alwaysBounceVertical = YES;
    sc.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:sc];
    [NSLayoutConstraint activateConstraints:@[
        [sc.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [sc.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [sc.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [sc.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    UIStackView *st = [UIStackView new];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 14;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [sc addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:sc.contentLayoutGuide.topAnchor constant:16],
        [st.leadingAnchor constraintEqualToAnchor:sc.contentLayoutGuide.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:sc.contentLayoutGuide.trailingAnchor constant:-16],
        [st.bottomAnchor constraintEqualToAnchor:sc.contentLayoutGuide.bottomAnchor constant:-24],
        [st.widthAnchor constraintEqualToAnchor:sc.frameLayoutGuide.widthAnchor constant:-32],
    ]];

    UILabel *tip = [UILabel new];
    tip.text = @"access token 有效期 1 小时。留空保存时只用 refresh token 续期。";
    tip.font = [UIFont systemFontOfSize:13];
    tip.textColor = dim;
    tip.numberOfLines = 0;
    [st addArrangedSubview:tip];

    // v1.19.1：默认一律不填，页面上不主动摆出令牌；点「读取已保存」才从钥匙串载入。
    self.reveal = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.reveal setTitle:@"读取已保存的凭据" forState:UIControlStateNormal];
    self.reveal.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [self.reveal setTitleColor:text forState:UIControlStateNormal];
    self.reveal.layer.cornerRadius = 12;
    self.reveal.layer.borderWidth = 1;
    self.reveal.layer.borderColor = line.CGColor;
    [self.reveal.heightAnchor constraintEqualToConstant:40].active = YES;
    [self.reveal addTarget:self action:@selector(revealTapped) forControlEvents:UIControlEventTouchUpInside];
    [st addArrangedSubview:self.reveal];

    NSString *savedAccess = [CCAPI accessToken], *savedRefresh = [CCAPI refreshToken], *savedCar = [CCAPI carId];
    self.tfAccess = [self fieldInStack:st title:@"access token" value:@"" card:card line:line text:text dim:dim];
    self.tfAccess.placeholder = savedAccess.length ? @"已保存在钥匙串 · 点上方按钮载入" : @"未保存";
    self.tfRefresh = [self fieldInStack:st title:@"refresh token" value:@"" card:card line:line text:text dim:dim];
    self.tfRefresh.placeholder = savedRefresh.length ? @"已保存在钥匙串 · 点上方按钮载入" : @"未保存";
    self.tfCar = [self fieldInStack:st title:@"carId" value:@"" card:card line:line text:text dim:dim];
    self.tfCar.placeholder = savedCar.length ? @"已保存在钥匙串 · 点上方按钮载入" : @"登录后自动填，或点上方按钮载入";
    // 控车码：控车页只负责下发，凭据集中在这里维护
    UILabel *pinTip = [UILabel new];
    pinTip.text = [NSString stringWithFormat:@"控车码（6 位，%@）",
                   [CCControl hasPin] ? @"已保存，重填可覆盖" : @"还没设置，控车需要它"];
    pinTip.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    pinTip.textColor = [CCControl hasPin] ? dim : [UZColorToken warn];
    pinTip.numberOfLines = 0;
    [st addArrangedSubview:pinTip];
    self.tfPin = [self fieldInStack:st title:@"控车码" value:@"" card:card line:line text:text dim:dim];
    self.tfPin.placeholder = [CCControl hasPin] ? @"已保存（留空表示不修改）" : @"例如 200328";
    self.tfPin.secureTextEntry = YES;
    self.tfPin.keyboardType = UIKeyboardTypeNumberPad;

    NSDictionary *prices = [CCAPI priceSnapshot];
    double oil = [prices[@"oil"] doubleValue];
    double pow_ = [prices[@"power"] doubleValue];
    self.tfOil = [self fieldInStack:st title:@"92# 油价（元/L）"
                              value:[NSString stringWithFormat:@"%.2f", oil > 0 ? oil : 7.35]
                               card:card line:line text:text dim:dim];
    self.tfPower = [self fieldInStack:st title:@"电价（元/kWh）"
                                value:[NSString stringWithFormat:@"%.2f", pow_ > 0 ? pow_ : 0.52]
                                 card:card line:line text:text dim:dim];
    self.tfOil.keyboardType = UIKeyboardTypeDecimalPad;
    self.tfPower.keyboardType = UIKeyboardTypeDecimalPad;

    self.status = [UILabel new];
    self.status.font = [UIFont systemFontOfSize:12];
    self.status.textColor = dim;
    self.status.numberOfLines = 0;
    [st addArrangedSubview:self.status];

    self.renew = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.renew setTitle:@"立即续期并保存" forState:UIControlStateNormal];
    self.renew.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [self.renew setTitleColor:Hex(@"#06110a") forState:UIControlStateNormal];
    self.renew.backgroundColor = accent;
    self.renew.layer.cornerRadius = 14;
    [self.renew.heightAnchor constraintEqualToConstant:50].active = YES;
    [self.renew addTarget:self action:@selector(renewTapped) forControlEvents:UIControlEventTouchUpInside];
    [st addArrangedSubview:self.renew];

    UIButton *save = [UIButton buttonWithType:UIButtonTypeSystem];
    [save setTitle:@"仅保存" forState:UIControlStateNormal];
    save.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [save setTitleColor:text forState:UIControlStateNormal];
    save.layer.cornerRadius = 14;
    save.layer.borderWidth = 1;
    save.layer.borderColor = line.CGColor;
    [save.heightAnchor constraintEqualToConstant:46].active = YES;
    [save addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    [st addArrangedSubview:save];

    [self refreshStatus];
}

- (UITextField *)fieldInStack:(UIStackView *)st title:(NSString *)t value:(NSString *)v
                         card:(UIColor *)card line:(UIColor *)line text:(UIColor *)text dim:(UIColor *)dim {
    UILabel *l = [UILabel new];
    l.text = t;
    l.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    l.textColor = dim;

    UIView *box = [UIView new];
    box.backgroundColor = card;
    box.layer.cornerRadius = 12;
    box.layer.borderWidth = 1;
    box.layer.borderColor = line.CGColor;
    [box.heightAnchor constraintEqualToConstant:46].active = YES;

    UITextField *tf = [UITextField new];
    tf.text = v;
    tf.textColor = text;
    tf.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.spellCheckingType = UITextSpellCheckingTypeNo;
    tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    tf.returnKeyType = UIReturnKeyDone;
    tf.delegate = self;
    tf.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:tf];
    [NSLayoutConstraint activateConstraints:@[
        [tf.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:12],
        [tf.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-12],
        [tf.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
    ]];

    [st addArrangedSubview:l];
    [st addArrangedSubview:box];
    return tf;
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf { [tf resignFirstResponder]; return YES; }

/// 读取 / 隐藏已保存的凭据：默认页面上不出现令牌，点一次载入，再点一次清回空白。
- (void)revealTapped {
    BOOL showing = self.tfAccess.text.length || self.tfRefresh.text.length || self.tfCar.text.length;
    if (showing) {
        self.tfAccess.text = @""; self.tfRefresh.text = @""; self.tfCar.text = @"";
        [self.reveal setTitle:@"读取已保存的凭据" forState:UIControlStateNormal];
        self.status.text = @"已隐藏 · 输入框现在为空，保存不会改动已有凭据";
        return;
    }
    NSString *a = [CCAPI accessToken] ?: @"", *r = [CCAPI refreshToken] ?: @"", *c = [CCAPI carId] ?: @"";
    if (!a.length && !r.length && !c.length) {
        self.status.text = @"本机没有保存过凭据：先登录，或手动粘贴后保存";
        return;
    }
    self.tfAccess.text = a; self.tfRefresh.text = r; self.tfCar.text = c;
    [self.reveal setTitle:@"隐藏已保存的凭据" forState:UIControlStateNormal];
    self.status.text = [NSString stringWithFormat:@"已读取：access %@ · refresh %@ · carId %@",
                        a.length ? @"在" : @"无", r.length ? @"在" : @"无", c.length ? @"在" : @"无"];
}

- (void)refreshStatus {
    NSDate *exp = [CCAPI expiryDate];
    if (!exp) {
        self.status.text = @"还没有续期记录，点下面的按钮换一次。";
        return;
    }
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"MM-dd HH:mm";
    double left = [exp timeIntervalSinceNow];
    self.status.text = [NSString stringWithFormat:@"access token 到期：%@（%@）",
                        [df stringFromDate:exp],
                        left > 0 ? [NSString stringWithFormat:@"剩 %.0f 分钟", left / 60] : @"已过期"];
}

- (void)close {
    // 模态弹出就关掉，被 push 进来就退回首页——两种都退得出去
    if (self.presentingViewController) { [self dismissViewControllerAnimated:YES completion:nil]; return; }
    if (self.navigationController.viewControllers.count > 1) { [self.navigationController popViewControllerAnimated:YES]; return; }
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)saveTapped {
    [self.view endEditing:YES];
    [CCAPI saveAccess:self.tfAccess.text refresh:self.tfRefresh.text carId:self.tfCar.text];
    if (self.tfPin.text.length >= 4) [CCControl setPinCode:self.tfPin.text];
    self.tfPin.text = @"";
    double oil = self.tfOil.text.doubleValue, pw = self.tfPower.text.doubleValue;
    NSError *priceError = nil;
    if (![CCAPI saveManualOilPrice:oil powerPrice:pw error:&priceError]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"价格保存失败" message:priceError.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self refreshStatus];
    [self resetCredentialFields];
    if (self.onChange) self.onChange();
}

/// 保存或读完就把令牌从界面上撤掉，只留「已保存在钥匙串」的状态。
- (void)resetCredentialFields {
    self.tfAccess.text = @""; self.tfRefresh.text = @""; self.tfCar.text = @"";
    [self.reveal setTitle:@"读取已保存的凭据" forState:UIControlStateNormal];
    self.tfAccess.placeholder = [CCAPI accessToken].length ? @"已保存在钥匙串 · 点上方按钮载入" : @"未保存";
    self.tfRefresh.placeholder = [CCAPI refreshToken].length ? @"已保存在钥匙串 · 点上方按钮载入" : @"未保存";
    self.tfCar.placeholder = [CCAPI carId].length ? @"已保存在钥匙串 · 点上方按钮载入" : @"登录后自动填，或点上方按钮载入";
}

- (void)renewTapped {
    [self.view endEditing:YES];
    if (self.busy) return;
    [self saveTapped];
    self.busy = YES;
    self.renew.enabled = NO;
    [self.renew setTitle:@"续期中…" forState:UIControlStateNormal];
    __weak typeof(self) w = self;
    [CCAPI refreshNow:^(NSString *token, NSError *e) {
        typeof(self) s = w;
        if (!s) return;
        s.busy = NO;
        s.renew.enabled = YES;
        [s.renew setTitle:@"立即续期并保存" forState:UIControlStateNormal];
        [s refreshStatus];
        if (e) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"续期失败"
                                                                      message:e.localizedDescription
                                                               preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
            [s presentViewController:a animated:YES completion:nil];
        } else {
            if (s.onChange) s.onChange();
        }
    }];
}

@end
