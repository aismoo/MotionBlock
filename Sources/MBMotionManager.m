#import "MBMotionManager.h"
#import "MBHookManager.h"
#import "MBMotionData.h"
#import "MBLogger.h"
#import <objc/runtime.h>
#import <CoreMotion/CoreMotion.h>
#import <os/lock.h>

// ============================================================================
// 透传型 start（无 handler）：透传原始实现 + verbose 日志。
// 数据对象层的归零已在 MBMotionDataInstall 完成，此处仅记录。
// ============================================================================

static void MBForwardStartAccel(id self, SEL _cmd) {
    MBLogVerbose(@"CMMotionManager.startAccelerometerUpdates (pass-through)");
    ((void (*)(id, SEL))MBHookOriginalIMP([CMMotionManager class], _cmd))(self, _cmd);
}

static void MBForwardStartGyro(id self, SEL _cmd) {
    MBLogVerbose(@"CMMotionManager.startGyroUpdates (pass-through)");
    ((void (*)(id, SEL))MBHookOriginalIMP([CMMotionManager class], _cmd))(self, _cmd);
}

static void MBForwardStartDeviceMotion(id self, SEL _cmd) {
    MBLogVerbose(@"CMMotionManager.startDeviceMotionUpdates (pass-through)");
    ((void (*)(id, SEL))MBHookOriginalIMP([CMMotionManager class], _cmd))(self, _cmd);
}

static void MBForwardStartMagnetometer(id self, SEL _cmd) {
    MBLogVerbose(@"CMMotionManager.startMagnetometerUpdates (pass-through)");
    ((void (*)(id, SEL))MBHookOriginalIMP([CMMotionManager class], _cmd))(self, _cmd);
}

// ============================================================================
// 同步 getter：调 original 取数据对象 → 运行时类检测归零 → 返回。
// 未启动时 original 返回 nil，直接透传（B 类语义下由数据对象层保证零值）。
// ============================================================================

static CMAccelerometerData *MBWrappedAccelData(id self, SEL _cmd) {
    CMAccelerometerData *(*orig)(id, SEL) =
        (CMAccelerometerData *(*)(id, SEL))MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return nil;
    CMAccelerometerData *data = orig(self, _cmd);
    MBEnsureRuntimeClassZeroed(data);
    return data;
}

static CMGyroData *MBWrappedGyroData(id self, SEL _cmd) {
    CMGyroData *(*orig)(id, SEL) =
        (CMGyroData *(*)(id, SEL))MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return nil;
    CMGyroData *data = orig(self, _cmd);
    MBEnsureRuntimeClassZeroed(data);
    return data;
}

static CMDeviceMotion *MBWrappedDeviceMotion(id self, SEL _cmd) {
    CMDeviceMotion *(*orig)(id, SEL) =
        (CMDeviceMotion *(*)(id, SEL))MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return nil;
    CMDeviceMotion *data = orig(self, _cmd);
    MBEnsureRuntimeClassZeroed(data);
    return data;
}

static CMMagnetometerData *MBWrappedMagnetometerData(id self, SEL _cmd) {
    CMMagnetometerData *(*orig)(id, SEL) =
        (CMMagnetometerData *(*)(id, SEL))MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return nil;
    CMMagnetometerData *data = orig(self, _cmd);
    MBEnsureRuntimeClassZeroed(data);
    return data;
}

// ============================================================================
// 异步 handler 包装：不改变启停语义（B 类），只保证回调数据对象归零。
// 包装块按 (handler 指针) 幂等缓存，避免重复包裹同一 handler。
// ============================================================================

// MBWrapLock 已移除：handler 包装无需额外锁（swizzle 由 MBHookManager 保证一次性）。

// 通用包装工厂：生成一个与原始 block 类型兼容的包装 block。
// 每个 ToQueue:withHandler: 变体使用独立的 typed 实现，保证 block 签名严格一致。

typedef void (^MBTypedAccelHandler)(CMAccelerometerData *, NSError *);
typedef void (^MBTypedGyroHandler)(CMGyroData *, NSError *);
typedef void (^MBTypedMagnetometerHandler)(CMMagnetometerData *, NSError *);
typedef void (^MBTypedDeviceMotionHandler)(CMDeviceMotion *, NSError *);

static void MBStartAccelToQueue(id self, SEL _cmd, NSOperationQueue *queue, MBTypedAccelHandler handler) {
    void (*orig)(id, SEL, NSOperationQueue *, MBTypedAccelHandler) =
        (void (*)(id, SEL, NSOperationQueue *, MBTypedAccelHandler))
            MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return;

    MBTypedAccelHandler wrapped = ^(CMAccelerometerData *data, NSError *error) {
        MBEnsureRuntimeClassZeroed(data);
        if (handler) handler(data, error);
    };
    orig(self, _cmd, queue, wrapped);
    MBLogVerbose(@"CMMotionManager.startAccelerometerUpdatesToQueue (wrapped)");
}

static void MBStartGyroToQueue(id self, SEL _cmd, NSOperationQueue *queue, MBTypedGyroHandler handler) {
    void (*orig)(id, SEL, NSOperationQueue *, MBTypedGyroHandler) =
        (void (*)(id, SEL, NSOperationQueue *, MBTypedGyroHandler))
            MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return;

    MBTypedGyroHandler wrapped = ^(CMGyroData *data, NSError *error) {
        MBEnsureRuntimeClassZeroed(data);
        if (handler) handler(data, error);
    };
    orig(self, _cmd, queue, wrapped);
    MBLogVerbose(@"CMMotionManager.startGyroUpdatesToQueue (wrapped)");
}

static void MBStartMagnetometerToQueue(id self, SEL _cmd, NSOperationQueue *queue, MBTypedMagnetometerHandler handler) {
    void (*orig)(id, SEL, NSOperationQueue *, MBTypedMagnetometerHandler) =
        (void (*)(id, SEL, NSOperationQueue *, MBTypedMagnetometerHandler))
            MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return;

    MBTypedMagnetometerHandler wrapped = ^(CMMagnetometerData *data, NSError *error) {
        MBEnsureRuntimeClassZeroed(data);
        if (handler) handler(data, error);
    };
    orig(self, _cmd, queue, wrapped);
    MBLogVerbose(@"CMMotionManager.startMagnetometerUpdatesToQueue (wrapped)");
}

static void MBStartDeviceMotionToQueue(id self, SEL _cmd, NSOperationQueue *queue, MBTypedDeviceMotionHandler handler) {
    void (*orig)(id, SEL, NSOperationQueue *, MBTypedDeviceMotionHandler) =
        (void (*)(id, SEL, NSOperationQueue *, MBTypedDeviceMotionHandler))
            MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return;

    MBTypedDeviceMotionHandler wrapped = ^(CMDeviceMotion *data, NSError *error) {
        MBEnsureRuntimeClassZeroed(data);
        if (handler) handler(data, error);
    };
    orig(self, _cmd, queue, wrapped);
    MBLogVerbose(@"CMMotionManager.startDeviceMotionUpdatesToQueue (wrapped)");
}

static void MBStartDeviceMotionRefFrameToQueue(id self, SEL _cmd,
                                               CMAttitudeReferenceFrame referenceFrame,
                                               NSOperationQueue *queue,
                                               MBTypedDeviceMotionHandler handler) {
    void (*orig)(id, SEL, CMAttitudeReferenceFrame, NSOperationQueue *, MBTypedDeviceMotionHandler) =
        (void (*)(id, SEL, CMAttitudeReferenceFrame, NSOperationQueue *, MBTypedDeviceMotionHandler))
            MBHookOriginalIMP([CMMotionManager class], _cmd);
    if (orig == NULL) return;

    MBTypedDeviceMotionHandler wrapped = ^(CMDeviceMotion *data, NSError *error) {
        MBEnsureRuntimeClassZeroed(data);
        if (handler) handler(data, error);
    };
    orig(self, _cmd, referenceFrame, queue, wrapped);
    MBLogVerbose(@"CMMotionManager.startDeviceMotionUpdatesUsingReferenceFrame (wrapped)");
}

// ============================================================================
// 安装
// ============================================================================

NSInteger MBMotionManagerInstall(void) {
    Class mm = [CMMotionManager class];
    NSInteger done = 0;

    if (MBHookSwizzle(mm, @selector(startAccelerometerUpdates),
                      (IMP)MBForwardStartAccel, "mm:startAccel") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(startGyroUpdates),
                      (IMP)MBForwardStartGyro, "mm:startGyro") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(startDeviceMotionUpdates),
                      (IMP)MBForwardStartDeviceMotion, "mm:startDeviceMotion") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(startMagnetometerUpdates),
                      (IMP)MBForwardStartMagnetometer, "mm:startMag") != NULL) done++;

    if (MBHookSwizzle(mm, @selector(startAccelerometerUpdatesToQueue:withHandler:),
                      (IMP)MBStartAccelToQueue, "mm:startAccelToQueue") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(startGyroUpdatesToQueue:withHandler:),
                      (IMP)MBStartGyroToQueue, "mm:startGyroToQueue") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(startDeviceMotionUpdatesToQueue:withHandler:),
                      (IMP)MBStartDeviceMotionToQueue, "mm:startDMToQueue") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(startDeviceMotionUpdatesUsingReferenceFrame:toQueue:withHandler:),
                      (IMP)MBStartDeviceMotionRefFrameToQueue, "mm:startDMRefFrameToQueue") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(startMagnetometerUpdatesToQueue:withHandler:),
                      (IMP)MBStartMagnetometerToQueue, "mm:startMagToQueue") != NULL) done++;

    if (MBHookSwizzle(mm, @selector(accelerometerData),
                      (IMP)MBWrappedAccelData, "mm:getter:accelerometerData") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(gyroData),
                      (IMP)MBWrappedGyroData, "mm:getter:gyroData") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(deviceMotion),
                      (IMP)MBWrappedDeviceMotion, "mm:getter:deviceMotion") != NULL) done++;
    if (MBHookSwizzle(mm, @selector(magnetometerData),
                      (IMP)MBWrappedMagnetometerData, "mm:getter:magnetometerData") != NULL) done++;

    // isAccelerometerActive / isGyroActive / isDeviceMotionActive / isMagnetometerActive
    // 不 hook：B 类语义下传感器照常运行，active 状态如实反映。
    // 数据恒为零已由数据对象层保证。

    return done;
}
