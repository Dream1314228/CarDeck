#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 统一的卡片 / 行 / 文字工厂，保证四个页面同一套间距与层级。
UIView *UZCard(void);
UILabel *UZLabel(id _Nullable text, UIFont *font, UIColor *color);
UIStackView *UZVStack(CGFloat spacing);
UIStackView *UZHStack(CGFloat spacing);
/// 一行「标签 —— 值」，值右对齐、等宽数字。
/// value 收 id：接口字段可能是 NSNumber，内部统一转字符串，避免 setText: 收到非字符串崩。
UIView *UZKeyValueRow(NSString *key, id _Nullable value, UIColor *_Nullable valueColor);
/// 卡片标题（小号、次要色、字重 500）
UILabel *UZCardTitle(NSString *text);
/// 说明文字（字号 11、三级字色、可多行）
UILabel *UZNote(id _Nullable text);
/// 把 child 四边贴到 parent 并留 inset
void UZPin(UIView *child, UIView *parent, CGFloat inset);
/// 指标块：小标题 + 大数字 + 单位（数据型页面的基本单元）
UIView *UZMetricTile(NSString *title, NSString *value, NSString *_Nullable unit, UIColor *_Nullable accent);
/// 状态胶囊：圆点 + 文案，on 时用 accent 填充
UIView *UZStatusChip(NSString *title, BOOL on, UIColor *_Nullable accent);
/// 一行小标签 + 值，比 UZKeyValueRow 更轻（用于密集信息）
UIView *UZMicroRow(NSString *key, NSString *value);

/// 卡片内部：标题 + 内容 stack，返回整卡；contentStack 供继续追加
UIView *UZSectionCard(NSString *title, UIStackView *_Nullable *_Nullable outStack);

#pragma mark - 玻璃质感（Liquid Glass）

/// 给页面铺柔和渐变底（替代纯色 background）
void UZGlassBackground(UIView *view);
/// 毛玻璃卡片
UIView *UZGlass(void);
/// 主视觉卡：渐变底 + 白字，返回容器，调用方往里加内容
UIView *UZHero(void);
/// 分组标题（大写小字）
UILabel *UZGroupHeader(NSString *text);
/// Bento 方块：图标 + 标题 + 副标题；wide=整行
UIControl *UZBento(NSString *title, NSString *sub, NSString *symbol, UIColor *tint, BOOL wide);
/// 信息块：标签 + 大值 + 脚注
UIView *UZInfoTile(NSString *label, NSString *value, NSString *unit,
                   NSString *foot, UIColor *tint, BOOL wide);

NS_ASSUME_NONNULL_END
