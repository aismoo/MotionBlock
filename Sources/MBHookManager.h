#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <os/lock.h>

/// Hook 记录表容量。全部目标 hook 数约 30，预留余量。
#define MB_MAX_HOOKS 64

/// 通过 method_setImplementation 安装 swizzle。
/// - 从 cls 沿 superclass 链向上查找方法实现（继承的方法在定义类上 swizzle）。
/// - 幂等：同一 (cls, sel) 重复调用返回缓存的 original IMP，不会二次交换。
/// - 线程安全：os_unfair_lock 保护记录表。
/// - 安全降级：类为 nil / 方法不存在时返回 NULL 并记录日志，不崩溃。
/// 返回保存的 original IMP（用于透传调用）；失败返回 NULL。
IMP MBHookSwizzle(Class cls, SEL sel, IMP replacement, const char *label);

/// 查询某 hook 保存的 original IMP。未安装返回 NULL。
IMP MBHookOriginalIMP(Class cls, SEL sel);

/// 已安装 hook 数量 / 总记录数（用于诚实日志与状态报告）。
NSInteger MBHookInstalledCount(void);
NSInteger MBHookRecordCount(void);

/// 当前 hook 状态快照：[{label, className, selector, installed, swizzledIn}]。
NSArray<NSDictionary<NSString *, id> *> *MBHookStatusReport(void);
