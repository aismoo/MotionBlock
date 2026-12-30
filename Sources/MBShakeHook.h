#import <Foundation/Foundation.h>

/// 第四层：UIKit 摇一摇事件拦截。
/// 1. UIResponder motionBegan:/motionEnded:/motionCancelled:withEvent: —
///    subtype == UIEventSubtypeMotionShake 时吞掉（不调 original），其余透传。
/// 2. UIWindow sendEvent: — 同样过滤 shake 事件，覆盖 App 子类直接
///    override motionEnded: 或在 sendEvent 内自行处理 shake 的情况。
/// 返回成功安装数（期望 4，见 MBShakeHookExpectedCount）。
NSInteger MBShakeHookInstall(void);

#define MBShakeHookExpectedCount 4

// 被 hook 吞掉的 motion 事件计数（合成自检观察点，主线程读写）。
NSInteger MBShakeBlockedEventCount(void);

