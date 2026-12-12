#import <Foundation/Foundation.h>

/// 字段解释自定义：把接口里的原始值映射成你想看到的说法。
/// 例：driverDoorLock=0 → 「已锁」，shiftPosition=7 → 「P」。
@interface UZFieldMap : NSObject

+ (instancetype)shared;

/// 某字段的全部映射：@{"0": @"已锁", "1": @"未锁"}
- (NSDictionary<NSString *, NSString *> *)mapFor:(NSString *)field;
/// 取显示文案；没有自定义则返回 fallback
- (NSString *)labelFor:(NSString *)field raw:(id)raw fallback:(NSString *)fallback;
/// 增删改
- (void)setLabel:(NSString *)label forField:(NSString *)field value:(NSString *)value;
- (void)removeField:(NSString *)field value:(NSString *)value;
- (void)resetField:(NSString *)field;
/// 已配置的字段名（排序后）
- (NSArray<NSString *> *)fields;
/// 常用字段清单（用于新建时提示）
+ (NSArray<NSArray<NSString *> *> *)suggestedFields;

@end
