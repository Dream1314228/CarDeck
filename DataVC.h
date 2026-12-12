#import <UIKit/UIKit.h>

/// 原始数据页：把接口给的字段按类别整理出来，可搜索、可整份复制
@interface DataVC : UIViewController

@property (nonatomic, copy) NSDictionary *data;    // car/data
@property (nonatomic, copy) NSDictionary *loc;     // car/location
@property (nonatomic, copy) NSDictionary *detail;  // v3/car/detail

@end
