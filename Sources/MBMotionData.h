#import <Foundation/Foundation.h>
#import <CoreMotion/CoreMotion.h>

/// 第二层：运动数据对象归零。
/// 对 CMAccelerometerData / CMGyroData / CMMagnetometerData /
/// CMDeviceMotion / CMAttitude 的公开取值 getter 做 swizzle，
/// 使同步读取、异步回调、缓存属性全部返回恒定零值。
/// 返回成功安装数（期望 11，见 MBMotionDataExpectedCount）。
NSInteger MBMotionDataInstall(void);

#define MBMotionDataExpectedCount 11

/// 确保给定数据对象实例的运行时类（可能是私有子类）的 getter 已归零。
/// 在异步 handler 包装与同步 getter 透传路径上调用；按类幂等。
/// 检测到私有子类覆盖时自动补 swizzle 并记录日志。
void MBEnsureRuntimeClassZeroed(id dataObject);

/// 运行期发现并修补的私有子类覆盖次数（供状态日志）。
NSInteger MBPrivateOverrideCount(void);
