#import <UIKit/UIKit.h>

/// 指令按钮（图标 + 标题），首页和控车页共用
@interface CCTile : UIControl
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, copy) NSString *cmd;
+ (instancetype)title:(NSString *)title symbol:(NSString *)symbol cmd:(NSString *)cmd;
@end
