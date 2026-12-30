#import <Foundation/Foundation.h>

/// MOTIONBLOCK_SELFTEST=1 时返回 YES，由 MBEntry 在启动 1 秒后触发自检。
BOOL MBSelfTestEnabled(void);

/// 依次运行加速度计 / 陀螺仪 / DeviceMotion / Shake 合成事件四项测试。
/// 每项测试独立记录 PASS/FAIL 日志；全部通过返回 YES。
/// 注意：必须在主线程运行（shake 合成事件测试依赖 UIKit）。
BOOL MBSelfTestRun(void);
