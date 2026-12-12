#import <UIKit/UIKit.h>

@interface SettingsVC : UIViewController
@property (nonatomic, copy) void (^onChange)(void);
@end
