#import "GyroscopeTest.h"
#import "MBLogger.h"
#import <CoreMotion/CoreMotion.h>

static BOOL MBGyroIsZero(CMRotationRate a) {
    return fabs(a.x) < 1e-9 && fabs(a.y) < 1e-9 && fabs(a.z) < 1e-9;
}

BOOL MBGyroscopeTestRun(void) {
    MBLog(@"--- gyro test begin ---");
    CMMotionManager *manager = [[CMMotionManager alloc] init];
    if (!manager.gyroAvailable) {
        MBLog(@"gyro test SKIP: gyro not available");
        return NO;
    }

    __block BOOL syncAllZero = YES;
    __block NSInteger syncSamples = 0;
    __block BOOL sawActive = NO;

    manager.gyroUpdateInterval = 0.05;
    [manager startGyroUpdates];

    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
    while ([deadline timeIntervalSinceNow] > 0) {
        CMGyroData *data = manager.gyroData;
        if (manager.isGyroActive) sawActive = YES;
        if (data != nil) {
            syncSamples++;
            CMRotationRate r = data.rotationRate;
            if (!MBGyroIsZero(r)) {
                syncAllZero = NO;
                MBLog(@"gyro sync FAIL: sample x=%f y=%f z=%f", r.x, r.y, r.z);
                break;
            }
        }
        usleep(20000);
    }
    MBLog(@"gyro sync: samples=%ld allZero=%d active=%d",
          (long)syncSamples, syncAllZero, sawActive);

    __block BOOL asyncAllZero = YES;
    __block BOOL asyncGotData = NO;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    NSOperationQueue *queue = [[NSOperationQueue alloc] init];
    manager.gyroUpdateInterval = 0.05;
    [manager startGyroUpdatesToQueue:queue withHandler:^(CMGyroData *data, NSError *error) {
        if (error != nil || data == nil) return;
        CMRotationRate r = data.rotationRate;
        if (!MBGyroIsZero(r)) {
            asyncAllZero = NO;
            MBLog(@"gyro async FAIL: x=%f y=%f z=%f", r.x, r.y, r.z);
        }
        asyncGotData = YES;
        dispatch_semaphore_signal(sem);
    }];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)));
    [manager stopGyroUpdates];
    [queue waitUntilAllOperationsAreFinished];
    MBLog(@"gyro async: gotData=%d allZero=%d", asyncGotData, asyncAllZero);

    BOOL ok = (syncSamples > 0) && syncAllZero && sawActive && asyncGotData && asyncAllZero;
    MBLog(ok ? @"gyro test PASS" : @"gyro test FAIL");
    return ok;
}
