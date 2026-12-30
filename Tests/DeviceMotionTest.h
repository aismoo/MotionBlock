#import <Foundation/Foundation.h>

/// DeviceMotion 测试：userAcceleration/gravity/rotationRate/magneticField
/// 恒为 0，attitude roll/pitch/yaw 为 0、quaternion 为 (0,0,0,1)。
/// 同步轮询 + 异步 handler 双路径校验。在主线程调用。
BOOL MBDeviceMotionTestRun(void);
