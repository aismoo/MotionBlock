#import "MBMotionData.h"
#import "MBHookManager.h"
#import "MBLogger.h"
#import <objc/runtime.h>
#import <os/lock.h>

// CMAttitude.quaternion 的公开类型为 CMQuaternion（CoreMotion 头文件定义：
// double x, y, z, w; 共 32 字节）。32 字节结构体在 arm64 上经内存（x8 指针）
// 间接返回。此处定义 ABI 等价类型：成员顺序与大小严格一致，避免额外依赖。
typedef struct {
    double x;
    double y;
    double z;
    double w;
} MBQuaternion4;

#pragma mark - 零值实现（签名与原始 getter 严格一致）

static CMAcceleration MBZeroAcceleration(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    return (CMAcceleration){ 0.0, 0.0, 0.0 };
}

static CMMagneticField MBZeroMagneticField(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    return (CMMagneticField){ 0.0f, 0.0f, 0.0f };
}

// CMDeviceMotion.magneticField 的类型是 CMCalibratedMagneticField
// { CMMagneticField field; int accuracy; }，共 16 字节。归零实现必须匹配
// 该布局，否则 accuracy 寄存器读到未初始化值。
typedef struct {
    CMMagneticField field;
    CMMagneticFieldCalibrationAccuracy accuracy;
} MBCalibratedMagneticFieldZero;

static MBCalibratedMagneticFieldZero MBZeroCalibratedMagneticField(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    MBCalibratedMagneticFieldZero z;
    z.field = (CMMagneticField){ 0.0f, 0.0f, 0.0f };
    z.accuracy = CMMagneticFieldCalibrationAccuracyUncalibrated;
    return z;
}

static double MBZeroAngle(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    return 0.0;
}

static MBQuaternion4 MBIdentityQuaternion(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    // 单位四元数：无旋转。x=y=z=0, w=1。
    return (MBQuaternion4){ 0.0, 0.0, 0.0, 1.0 };
}

#pragma mark - 安装

NSInteger MBMotionDataInstall(void) {
    NSInteger done = 0;

    // CMAccelerometerData.acceleration
    if (MBHookSwizzle([CMAccelerometerData class], @selector(acceleration),
                      (IMP)MBZeroAcceleration, "data:accelerometerData.acceleration")) done++;

    // CMGyroData.rotationRate
    if (MBHookSwizzle([CMGyroData class], @selector(rotationRate),
                      (IMP)MBZeroAcceleration, "data:gyroData.rotationRate")) done++;

    // CMMagnetometerData.magneticField
    if (MBHookSwizzle([CMMagnetometerData class], @selector(magneticField),
                      (IMP)MBZeroMagneticField, "data:magnetometerData.magneticField")) done++;

    // CMDeviceMotion 向量字段
    if (MBHookSwizzle([CMDeviceMotion class], @selector(userAcceleration),
                      (IMP)MBZeroAcceleration, "data:deviceMotion.userAcceleration")) done++;
    if (MBHookSwizzle([CMDeviceMotion class], @selector(gravity),
                      (IMP)MBZeroAcceleration, "data:deviceMotion.gravity")) done++;
    if (MBHookSwizzle([CMDeviceMotion class], @selector(rotationRate),
                      (IMP)MBZeroAcceleration, "data:deviceMotion.rotationRate")) done++;
    if (MBHookSwizzle([CMDeviceMotion class], @selector(magneticField),
                      (IMP)MBZeroCalibratedMagneticField, "data:deviceMotion.magneticField")) done++;

    // CMAttitude 姿态
    if (MBHookSwizzle([CMAttitude class], @selector(roll),
                      (IMP)MBZeroAngle, "data:attitude.roll")) done++;
    if (MBHookSwizzle([CMAttitude class], @selector(pitch),
                      (IMP)MBZeroAngle, "data:attitude.pitch")) done++;
    if (MBHookSwizzle([CMAttitude class], @selector(yaw),
                      (IMP)MBZeroAngle, "data:attitude.yaw")) done++;
    if (MBHookSwizzle([CMAttitude class], @selector(quaternion),
                      (IMP)MBIdentityQuaternion, "data:attitude.quaternion")) done++;

    return done;
}

#pragma mark - 私有子类检测与修补

typedef struct {
    Class cls;      // 公开基类
    SEL sel;
    IMP imp;        // 归零实现
    const char *label;
} MBZeroProbe;

#define MB_ZERO_PROBE_COUNT 11
static MBZeroProbe MBZeroProbes[MB_ZERO_PROBE_COUNT];
static dispatch_once_t MBZeroProbesOnce;

static void MBInitZeroProbes(void) {
    // 消息发送（[Class class] / @selector）不是 C 编译期常量，表改为运行时填充。
    dispatch_once(&MBZeroProbesOnce, ^{
        MBZeroProbes[0]  = (MBZeroProbe){ [CMAccelerometerData class], @selector(acceleration),     (IMP)MBZeroAcceleration,   "acceleration" };
        MBZeroProbes[1]  = (MBZeroProbe){ [CMGyroData class],          @selector(rotationRate),     (IMP)MBZeroAcceleration,   "rotationRate(gyro)" };
        MBZeroProbes[2]  = (MBZeroProbe){ [CMMagnetometerData class],  @selector(magneticField),    (IMP)MBZeroMagneticField,  "magneticField(mag)" };
        MBZeroProbes[3]  = (MBZeroProbe){ [CMDeviceMotion class],      @selector(userAcceleration), (IMP)MBZeroAcceleration,   "userAcceleration" };
        MBZeroProbes[4]  = (MBZeroProbe){ [CMDeviceMotion class],      @selector(gravity),          (IMP)MBZeroAcceleration,   "gravity" };
        MBZeroProbes[5]  = (MBZeroProbe){ [CMDeviceMotion class],      @selector(rotationRate),     (IMP)MBZeroAcceleration,   "rotationRate(dm)" };
        MBZeroProbes[6]  = (MBZeroProbe){ [CMDeviceMotion class],      @selector(magneticField),    (IMP)MBZeroCalibratedMagneticField, "magneticField(dm)" };
        MBZeroProbes[7]  = (MBZeroProbe){ [CMAttitude class],          @selector(roll),             (IMP)MBZeroAngle,          "roll" };
        MBZeroProbes[8]  = (MBZeroProbe){ [CMAttitude class],          @selector(pitch),            (IMP)MBZeroAngle,          "pitch" };
        MBZeroProbes[9]  = (MBZeroProbe){ [CMAttitude class],          @selector(yaw),              (IMP)MBZeroAngle,          "yaw" };
        MBZeroProbes[10] = (MBZeroProbe){ [CMAttitude class],          @selector(quaternion),       (IMP)MBIdentityQuaternion, "quaternion" };
    });
}

static os_unfair_lock MBSeenLock = OS_UNFAIR_LOCK_INIT;
static Class MBSeenClasses[64];
static NSInteger MBSeenCount = 0;
static NSInteger MBPrivateOverrides = 0;

static BOOL MBMarkSeenLocked(Class cls) {
    for (NSInteger i = 0; i < MBSeenCount; i++) {
        if (MBSeenClasses[i] == cls) return YES;
    }
    if (MBSeenCount < 64) MBSeenClasses[MBSeenCount++] = cls;
    return NO;
}

void MBEnsureRuntimeClassZeroed(id dataObject) {
    if (dataObject == nil) return;
    MBInitZeroProbes();
    Class runtimeClass = object_getClass(dataObject);
    if (runtimeClass == nil) return;

    // 每个运行时类只扫描一次；扫描本身幂等，重复无副作用。
    os_unfair_lock_lock(&MBSeenLock);
    BOOL firstSeen = !MBMarkSeenLocked(runtimeClass);
    os_unfair_lock_unlock(&MBSeenLock);
    if (!firstSeen) return;

    for (NSUInteger i = 0; i < MB_ZERO_PROBE_COUNT; i++) {
        const MBZeroProbe *probe = &MBZeroProbes[i];
        if (![dataObject isKindOfClass:probe->cls]) continue;

        Method method = class_getInstanceMethod(runtimeClass, probe->sel);
        if (method == NULL) continue;

        // 若实现即基类已 swizzle 的归零实现（继承而来），无需处理。
        if (method_getImplementation(method) == probe->imp) continue;

        // 运行时类自行覆盖了该 getter（私有子类）→ 在运行时类上补 swizzle。
        IMP saved = MBHookSwizzle(runtimeClass, probe->sel, probe->imp, "data:subclass-patch");
        if (saved != NULL) {
            os_unfair_lock_lock(&MBSeenLock);
            MBPrivateOverrides++;
            os_unfair_lock_unlock(&MBSeenLock);
            MBLog(@"Private subclass override detected and patched: %@.%s",
                  NSStringFromClass(runtimeClass), probe->label);
        }
    }
}

NSInteger MBPrivateOverrideCount(void) {
    os_unfair_lock_lock(&MBSeenLock);
    NSInteger count = MBPrivateOverrides;
    os_unfair_lock_unlock(&MBSeenLock);
    return count;
}
