#import "MBShakeHook.h"
#import "MBHookManager.h"
#import "MBLogger.h"
#import <UIKit/UIKit.h>

// UIEventSubtypeMotionShake == 1 << 8 == 256（iOS 3.2+ 恒定值）。
static const NSInteger MBShakeSubtype = 1 << 8;

#pragma mark - 第一道：UIResponder motion* 拦截

// 真实签名（UIResponder.h）：- (void)motionEnded:(UIEventSubtype)motion
// withEvent:(UIEvent *)event —— 第一个参数是 UIEventSubtype，第二个是事件对象。
// 拦截计数供合成自检（MBSelfTest）观察。
static NSInteger MBShakeBlockCounter = 0;

NSInteger MBShakeBlockedEventCount(void) {
    return MBShakeBlockCounter;
}

static void MBInterceptedMotionBegan(id self, SEL _cmd, UIEventSubtype subtype, UIEvent *event) {
    (void)event;
    if (subtype == MBShakeSubtype) {
        MBShakeBlockCounter++;
        MBLogVerbose(@"Shake blocked at motionBegan: (%@)", NSStringFromClass([self class]));
        return;
    }
    void (*orig)(id, SEL, UIEventSubtype, UIEvent *) =
        (void (*)(id, SEL, UIEventSubtype, UIEvent *))
            MBHookOriginalIMP([UIResponder class], _cmd);
    if (orig == NULL) return;
    orig(self, _cmd, subtype, event);
}

static void MBInterceptedMotionEnded(id self, SEL _cmd, UIEventSubtype subtype, UIEvent *event) {
    (void)event;
    if (subtype == MBShakeSubtype) {
        MBShakeBlockCounter++;
        MBLogVerbose(@"Shake blocked at motionEnded: (%@)", NSStringFromClass([self class]));
        return;
    }
    void (*orig)(id, SEL, UIEventSubtype, UIEvent *) =
        (void (*)(id, SEL, UIEventSubtype, UIEvent *))
            MBHookOriginalIMP([UIResponder class], _cmd);
    if (orig == NULL) return;
    orig(self, _cmd, subtype, event);
}

static void MBInterceptedMotionCancelled(id self, SEL _cmd, UIEventSubtype subtype, UIEvent *event) {
    (void)event;
    if (subtype == MBShakeSubtype) {
        MBShakeBlockCounter++;
        MBLogVerbose(@"Shake blocked at motionCancelled: (%@)", NSStringFromClass([self class]));
        return;
    }
    void (*orig)(id, SEL, UIEventSubtype, UIEvent *) =
        (void (*)(id, SEL, UIEventSubtype, UIEvent *))
            MBHookOriginalIMP([UIResponder class], _cmd);
    if (orig == NULL) return;
    orig(self, _cmd, subtype, event);
}

#pragma mark - 第二道：UIWindow sendEvent 过滤

static BOOL MBInterceptedSendEvent(id self, SEL _cmd, UIEvent *event) {
    if (event != nil &&
        event.type == UIEventTypeMotion &&
        event.subtype == MBShakeSubtype) {
        MBLogVerbose(@"Shake event dropped at UIWindow.sendEvent: (%@)", NSStringFromClass([self class]));
        // 吞掉：不进 hit-test / responder chain，App 无法收到 shake。
        return YES;
    }
    BOOL (*orig)(id, SEL, UIEvent *) =
        (BOOL (*)(id, SEL, UIEvent *))MBHookOriginalIMP([UIWindow class], _cmd);
    if (orig == NULL) return NO;
    return orig(self, _cmd, event);
}

#pragma mark - 安装

NSInteger MBShakeHookInstall(void) {
    NSInteger done = 0;

    if (MBHookSwizzle([UIResponder class], @selector(motionBegan:withEvent:),
                      (IMP)MBInterceptedMotionBegan, "shake:motionBegan") != NULL) done++;
    if (MBHookSwizzle([UIResponder class], @selector(motionEnded:withEvent:),
                      (IMP)MBInterceptedMotionEnded, "shake:motionEnded") != NULL) done++;
    if (MBHookSwizzle([UIResponder class], @selector(motionCancelled:withEvent:),
                      (IMP)MBInterceptedMotionCancelled, "shake:motionCancelled") != NULL) done++;
    if (MBHookSwizzle([UIWindow class], @selector(sendEvent:),
                      (IMP)MBInterceptedSendEvent, "shake:sendEvent") != NULL) done++;

    return done;
}
