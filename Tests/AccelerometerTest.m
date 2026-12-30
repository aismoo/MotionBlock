#import "AccelerometerTest.h"
#import "MBLogger.h"
#import <CoreMotion/CoreMotion.h>

static BOOL MBAccelIsZero(CMAcceleration a) {
    return fabs(a.x) < 1e-9 && fabs(a.y) < 1e-9 && fabs(a.z) < 1e-9;
}

BOOL MBAccelerometerTestRun(void) {
    MBLog(@"--- accel test begin ---");
    CMMotionManager *manager = [[CMMotionManager alloc] init];
    if (!manager.accelerometerAvailable) {
        MBLog(@"accel test SKIP: accelerometer not available");
        return NO;
    }

    __block BOOL syncAllZero = YES;
    __block NSInteger syncSamples = 0;
    __block BOOL sawActive = NO;

    manager.accelerometerUpdateInterval = 0.05;
    [manager startAccelerometerUpdates];

    // 同步轮询：2 秒 deadline，每 20ms 读一次 accelerometerData。
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
    while ([deadline timeIntervalSinceNow] > 0) {
        CMAccelerometerData *data = manager.accelerometerData;
        if (manager.isAccelerometerActive) sawActive = YES;
        if (data != nil) {
            syncSamples++;
            CMAcceleration a = data.acceleration;
            if (!MBAccelIsZero(a)) {
                syncAllZero = NO;
                MBLog(@"accel sync FAIL: sample x=%f y=%f z=%f", a.x, a.y, a.z);
                break;
            }
        }
        usleep(20000);
    }
    MBLog(@"accel sync: samples=%ld allZero=%d active=%d",
          (long)syncSamples, syncAllZero, sawActive);

    // 异步 handler：后台队列，信号量等待首帧（最多 3 秒）。
    __block BOOL asyncAllZero = YES;
    __block BOOL asyncGotData = NO;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    NSOperationQueue *queue = [[NSOperationQueue alloc] init];
    manager.accelerometerUpdateInterval = 0.05;
    [manager startAccelerometerUpdatesToQueue:queue withHandler:^(CMAccelerometerData *data, NSError *error) {
        if (error != nil || data == nil) return;
        CMAcceleration a = data.acceleration;
        if (!MBAccelIsZero(a)) {
            asyncAllZero = NO;
            MBLog(@"accel async FAIL: x=%f y=%f z=%f", a.x, a.y, a.z);
        }
        asyncGotData = YES;
        dispatch_semaphore_signal(sem);
    }];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)));
    [manager stopAccelerometerUpdates];
    [queue waitUntilAllOperationsAreFinished];
    MBLog(@"accel async: gotData=%d allZero=%d", asyncGotData, asyncAllZero);

    BOOL ok = (syncSamples > 0) && syncAllZero && sawActive && asyncGotData && asyncAllZero;
    MBLog(ok ? @"accel test PASS" : @"accel test FAIL");
    return ok;
}
