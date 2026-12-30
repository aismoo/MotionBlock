#import "MBSelfTest.h"
#import <UIKit/UIKit.h>
#import "MBLogger.h"
#import "MBShakeHook.h"
#import "AccelerometerTest.h"
#import "GyroscopeTest.h"
#import "DeviceMotionTest.h"

BOOL MBShakeSyntheticTestRun(void);

BOOL MBSelfTestEnabled(void) {
    static BOOL enabled = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *flag = [[NSProcessInfo processInfo] environment][@"MOTIONBLOCK_SELFTEST"];
        enabled = (flag != nil && [flag isEqualToString:@"1"]);
    });
    return enabled;
}

BOOL MBSelfTestRun(void) {
    MBLog(@"===== Self-test begin =====");

    BOOL accel = MBAccelerometerTestRun();
    BOOL gyro  = MBGyroscopeTestRun();
    BOOL dm    = MBDeviceMotionTestRun();
    BOOL shake = MBShakeSyntheticTestRun();

    BOOL ok = accel && gyro && dm && shake;
    MBLog(@"===== Self-test end: %s (accel=%d gyro=%d deviceMotion=%d shake=%d) =====",
          ok ? "PASS" : "FAIL", accel, gyro, dm, shake);
    return ok;
}

// ----------------------------------------------------------------------------
// Shake 合成事件测试：
// 直接向 UIResponder 实例发送 motionEnded/motionBegan（swizzle 后的实现），
// 通过 MBShakeBlockedEventCount() 观察拦截是否生效：
//   a) subtype = UIEventSubtypeMotionShake(256) → 被吞掉，计数 +1；
//   b) subtype = UIEventSubtypeRemoteControlPlay(1000) → 透传，计数不变。
// UIEvent 无公开构造器可指定 subtype，用 UIEvent 子类伪造事件对象。
// UIWindow.sendEvent: 层过滤在真机第三方 App 中验证（见测试报告 T09）。
// ----------------------------------------------------------------------------

@interface MBFakeShakeEvent : UIEvent
@end
@implementation MBFakeShakeEvent
- (UIEventSubtype)subtype { return UIEventSubtypeMotionShake; }
- (UIEventType)type { return UIEventTypeMotion; }
@end

@interface MBFakeOtherEvent : UIEvent
@end
@implementation MBFakeOtherEvent
- (UIEventSubtype)subtype { return UIEventSubtypeRemoteControlPlay; }
- (UIEventType)type { return UIEventTypeMotion; }
@end

static BOOL MBRunShakeSynthetic(void) {
    if (![NSThread isMainThread]) {
        __block BOOL result = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{ result = MBRunShakeSynthetic(); });
        return result;
    }

    // hook 装在 UIResponder 类上；未覆写 motion* 的实例直接命中 swizzle 实现。
    UIResponder *responder = [[UIResponder alloc] init];
    const NSInteger before = MBShakeBlockedEventCount();

    // a) shake 事件应被吞掉
    [responder motionEnded:UIEventSubtypeMotionShake
                  withEvent:[[MBFakeShakeEvent alloc] init]];
    BOOL shakeSwallowed = (MBShakeBlockedEventCount() == before + 1);
    MBLog(shakeSwallowed ? @"shake-event PASS: motionEnded(shake) swallowed"
                         : @"shake-event FAIL: motionEnded(shake) not blocked");

    // b) 非 shake motion 事件应透传（原始实现为空操作，计数不变）
    [responder motionEnded:UIEventSubtypeMotionShake
                  withEvent:[[MBFakeOtherEvent alloc] init]];
    BOOL otherForwarded = (MBShakeBlockedEventCount() == before + 1);
    MBLog(otherForwarded ? @"shake-event PASS: non-shake motion event forwarded"
                         : @"shake-event FAIL: non-shake motion event was swallowed");

    // c) motionBegan 同样拦截
    [responder motionBegan:UIEventSubtypeMotionShake
                  withEvent:[[MBFakeShakeEvent alloc] init]];
    BOOL beganSwallowed = (MBShakeBlockedEventCount() == before + 2);
    MBLog(beganSwallowed ? @"shake-event PASS: motionBegan(shake) swallowed"
                         : @"shake-event FAIL: motionBegan(shake) not blocked");

    return shakeSwallowed && otherForwarded && beganSwallowed;
}

BOOL MBShakeSyntheticTestRun(void) {
    return MBRunShakeSynthetic();
}
