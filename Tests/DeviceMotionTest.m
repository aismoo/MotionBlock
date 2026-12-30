#import "DeviceMotionTest.h"
#import "MBLogger.h"
#import <CoreMotion/CoreMotion.h>

static BOOL MBVec3Zero(float x, float y, float z) {
    return fabs(x) < 1e-9f && fabs(y) < 1e-9f && fabs(z) < 1e-9f;
}

static BOOL MBAccelZero(CMAcceleration v) {
    return MBVec3Zero(v.x, v.y, v.z);
}

static BOOL MBAttitudeIsZero(CMAttitude *attitude) {
    if (attitude == nil) return NO;
    if (fabs(attitude.roll) > 1e-9 || fabs(attitude.pitch) > 1e-9 || fabs(attitude.yaw) > 1e-9) {
        return NO;
    }
    // quaternion 公开类型为 CMQuaternion（double x,y,z,w），单位四元数 w=1。
    CMQuaternion q = attitude.quaternion;
    return MBVec3Zero((float)q.x, (float)q.y, (float)q.z) && fabs(q.w - 1.0) < 1e-9;
}

static BOOL MBDeviceMotionFullyZero(CMDeviceMotion *motion) {
    if (motion == nil) return NO;
    // magneticField 是 CMCalibratedMagneticField { field; accuracy; }，取 field 校验。
    CMCalibratedMagneticField cm = motion.magneticField;
    return MBAccelZero(motion.userAcceleration)
        && MBAccelZero(motion.gravity)
        && MBVec3Zero(motion.rotationRate.x, motion.rotationRate.y, motion.rotationRate.z)
        && MBVec3Zero(cm.field.x, cm.field.y, cm.field.z)
        && MBAttitudeIsZero(motion.attitude);
}

BOOL MBDeviceMotionTestRun(void) {
    MBLog(@"--- deviceMotion test begin ---");
    CMMotionManager *manager = [[CMMotionManager alloc] init];
    if (!manager.deviceMotionAvailable) {
        MBLog(@"deviceMotion test SKIP: device motion not available");
        return NO;
    }

    __block BOOL syncAllZero = YES;
    __block NSInteger syncSamples = 0;
    __block BOOL sawActive = NO;

    manager.deviceMotionUpdateInterval = 0.05;
    [manager startDeviceMotionUpdates];

    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
    while ([deadline timeIntervalSinceNow] > 0) {
        CMDeviceMotion *motion = manager.deviceMotion;
        if (manager.isDeviceMotionActive) sawActive = YES;
        if (motion != nil) {
            syncSamples++;
            if (!MBDeviceMotionFullyZero(motion)) {
                syncAllZero = NO;
                CMCalibratedMagneticField cm = motion.magneticField;
                MBLog(@"deviceMotion sync FAIL: ua=(%f,%f,%f) g=(%f,%f,%f) rr=(%f,%f,%f) mf=(%f,%f,%f) att rpy=(%f,%f,%f)",
                      motion.userAcceleration.x, motion.userAcceleration.y, motion.userAcceleration.z,
                      motion.gravity.x, motion.gravity.y, motion.gravity.z,
                      motion.rotationRate.x, motion.rotationRate.y, motion.rotationRate.z,
                      cm.field.x, cm.field.y, cm.field.z,
                      motion.attitude.roll, motion.attitude.pitch, motion.attitude.yaw);
                break;
            }
        }
        usleep(20000);
    }
    MBLog(@"deviceMotion sync: samples=%ld allZero=%d active=%d",
          (long)syncSamples, syncAllZero, sawActive);

    __block BOOL asyncAllZero = YES;
    __block BOOL asyncGotData = NO;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    NSOperationQueue *queue = [[NSOperationQueue alloc] init];
    manager.deviceMotionUpdateInterval = 0.05;
    [manager startDeviceMotionUpdatesToQueue:queue withHandler:^(CMDeviceMotion *motion, NSError *error) {
        if (error != nil || motion == nil) return;
        if (!MBDeviceMotionFullyZero(motion)) {
            asyncAllZero = NO;
            MBLog(@"deviceMotion async FAIL");
        }
        asyncGotData = YES;
        dispatch_semaphore_signal(sem);
    }];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)));
    [manager stopDeviceMotionUpdates];
    [queue waitUntilAllOperationsAreFinished];
    MBLog(@"deviceMotion async: gotData=%d allZero=%d", asyncGotData, asyncAllZero);

    BOOL ok = (syncSamples > 0) && syncAllZero && sawActive && asyncGotData && asyncAllZero;
    MBLog(ok ? @"deviceMotion test PASS" : @"deviceMotion test FAIL");
    return ok;
}
