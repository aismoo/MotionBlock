#import <Foundation/Foundation.h>

/// 第一层 + 第三层：CMMotionManager 入口拦截与异步回调包装。
/// 策略为 B 类（恒定零值）：不阻止 start，不返回 nil；
/// 传感器照常 active，但所有交付的数据对象经 MBEnsureRuntimeClassZeroed 归零。
/// 返回成功安装数（期望 13，见 MBMotionManagerExpectedCount）。
NSInteger MBMotionManagerInstall(void);

#define MBMotionManagerExpectedCount 13
