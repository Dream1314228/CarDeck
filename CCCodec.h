#import <Foundation/Foundation.h>

/// 运行时取回字符串：密文为 base64(明文 与 4 字节密钥循环异或)。
/// 包内不保存明文，静态扫描与 strings 都拿不到接口地址。
FOUNDATION_EXPORT NSString *CCDec(NSString *cipher);

/// 同上，但解出来的模板参与格式化（路径里带 %@ 的情况）。
FOUNDATION_EXPORT NSString *CCFmt(NSString *cipher, ...);

#define CCX(x) CCDec(x)
