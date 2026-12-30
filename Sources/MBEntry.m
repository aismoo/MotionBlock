#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "MBLogger.h"
#import "MBHookManager.h"
#import "MBMotionData.h"
#import "MBMotionManager.h"
#import "MBShakeHook.h"

// 自检模块（Tests/MBSelfTest.m，随 dylib 一并编译）。
// MBSelfTestEnabled 读取 MOTIONBLOCK_SELFTEST 环境变量；
// MBSelfTestRun 编排加速度计/陀螺仪/DeviceMotion/shake 四项测试。
extern BOOL MBSelfTestEnabled(void);
extern BOOL MBSelfTestRun(void);

__attribute__((constructor))
static void MBEntryConstructor(void) {
    // ---- 环境信息 ----
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"(unknown)";
    MBLog(@"Loaded");
    MBLog(@"Bundle ID: %@", bundleID);
    MBLog(@"iOS %@ (%@)",
          [UIDevice currentDevice].systemVersion ?: @"?",
          [UIDevice currentDevice].model ?: @"?");

    // ---- 第一/二层：数据对象归零 ----
    NSInteger dataDone = MBMotionDataInstall();
    if (dataDone >= MBMotionDataExpectedCount) {
        MBLog(@"Motion Data Blocked (%ld/%ld getters zeroed)",
              (long)dataDone, (long)MBMotionDataExpectedCount);
    } else {
        MBLog(@"Motion Data PARTIAL: %ld/%ld getters zeroed",
              (long)dataDone, (long)MBMotionDataExpectedCount);
    }

    // ---- 第一/三层：CMMotionManager 入口 + 异步回调包装 ----
    NSInteger mmDone = MBMotionManagerInstall();
    if (mmDone >= MBMotionManagerExpectedCount) {
        MBLog(@"CoreMotion Hook Installed (%ld/%ld)",
              (long)mmDone, (long)MBMotionManagerExpectedCount);
    } else {
        MBLog(@"CoreMotion Hook PARTIAL: %ld/%ld",
              (long)mmDone, (long)MBMotionManagerExpectedCount);
    }

    // ---- 第四层：UIKit Shake ----
    NSInteger shakeDone = MBShakeHookInstall();
    if (shakeDone >= MBShakeHookExpectedCount) {
        MBLog(@"Shake Hook Installed (%ld/%ld)",
              (long)shakeDone, (long)MBShakeHookExpectedCount);
    } else {
        MBLog(@"Shake Hook PARTIAL: %ld/%ld",
              (long)shakeDone, (long)MBShakeHookExpectedCount);
    }

    NSInteger total = dataDone + mmDone + shakeDone;
    NSInteger expected = MBMotionDataExpectedCount + MBMotionManagerExpectedCount + MBShakeHookExpectedCount;
    if (total >= expected) {
        MBLog(@"Motion Data Blocked — all %ld hooks active", (long)expected);
    } else {
        MBLog(@"INITIALIZE PARTIAL: %ld/%ld hooks active; see log above", (long)total, (long)expected);
    }

    // ---- 可选自检（MOTIONBLOCK_SELFTEST=1 时执行）----
    if (MBSelfTestEnabled()) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            BOOL ok = MBSelfTestRun();
            MBLog(ok ? @"Self-test: PASS" : @"Self-test: FAIL");
        });
    }
}

NSString *MBStatusSummary(void) {
    return [NSString stringWithFormat:@"installed=%ld privateOverrides=%ld",
            (long)MBHookInstalledCount(), (long)MBPrivateOverrideCount()];
}
