#import "CCTile.h"
#import "UZDesignTokens.h"
#import "UZWidgets.h"

@implementation CCTile

+ (instancetype)title:(NSString *)title symbol:(NSString *)symbol cmd:(NSString *)cmd {
    CCTile *t = [CCTile new];
    t.translatesAutoresizingMaskIntoConstraints = NO;
    t.backgroundColor = [UIColor colorWithWhite:1 alpha:0.55];
    t.layer.cornerRadius = 14;
    t.layer.borderWidth = 1;
    t.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.85].CGColor;
    t.cmd = cmd;

    UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    ic.translatesAutoresizingMaskIntoConstraints = NO;
    ic.tintColor = [UZColorToken brandDeep];
    ic.contentMode = UIViewContentModeScaleAspectFit;
    [t addSubview:ic];

    UILabel *l = UZLabel(title, [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold],
                         [UZColorToken textPrimary]);
    l.numberOfLines = 1;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.8;
    [t addSubview:l];

    [NSLayoutConstraint activateConstraints:@[
        [ic.leadingAnchor constraintEqualToAnchor:t.leadingAnchor constant:12],
        [ic.centerYAnchor constraintEqualToAnchor:t.centerYAnchor],
        [ic.widthAnchor constraintEqualToConstant:18],
        [ic.heightAnchor constraintEqualToConstant:18],
        [l.leadingAnchor constraintEqualToAnchor:ic.trailingAnchor constant:8],
        [l.trailingAnchor constraintLessThanOrEqualToAnchor:t.trailingAnchor constant:-10],
        [l.centerYAnchor constraintEqualToAnchor:t.centerYAnchor],
        [t.heightAnchor constraintEqualToConstant:52]]];
    t.label = l;
    t.icon = ic;
    return t;
}

- (void)setEnabled:(BOOL)e { [super setEnabled:e]; self.alpha = e ? 1 : 0.45; }
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    self.backgroundColor = h ? [UIColor colorWithWhite:1 alpha:0.85] : [UIColor colorWithWhite:1 alpha:0.55];
}

@end

