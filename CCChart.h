#import <UIKit/UIKit.h>

/// 环形进度（紫色主题，中心显示数值与标题）
@interface CCRing : UIView
@property (nonatomic) double progress;      // 0..1
@property (nonatomic, copy) NSString *value;    // 中心大字
@property (nonatomic, copy) NSString *caption;  // 中心小字
@property (nonatomic, strong) UIColor *tint;
@end

/// 柱状图：values 与 labels 等长；colors 可为空（默认紫色渐变）
@interface CCBars : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *values;
@property (nonatomic, copy) NSArray<NSString *> *labels;
@property (nonatomic, copy) NSArray<NSNumber *> *colors;   // 0 紫 1 亮紫 2 橙 3 绿
@property (nonatomic, copy) NSString *unit;
@property (nonatomic) double maxValue;      // <=0 自动
@end

/// 折线图：支持高亮一个点（离群单体）
@interface CCLine : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *values;
@property (nonatomic, copy) NSString *leftLabel;
@property (nonatomic, copy) NSString *rightLabel;
@property (nonatomic) NSInteger highlightIndex;
@property (nonatomic, copy) NSString *unit;
@end
