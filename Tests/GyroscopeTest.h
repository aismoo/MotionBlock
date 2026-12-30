#import <Foundation/Foundation.h>

/// 陀螺仪测试：同步 getter 轮询 + 异步 handler 校验。
/// rotationRate 恒为 0 且传感器 active 时返回 YES。在主线程调用。
BOOL MBGyroscopeTestRun(void);
