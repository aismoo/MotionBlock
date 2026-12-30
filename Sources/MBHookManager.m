#import "MBHookManager.h"
#import "MBLogger.h"

typedef struct {
    Class cls;          // 调用方传入的类
    SEL sel;
    Class swizzledIn;   // 实际执行 method_setImplementation 的类
    IMP original;
    IMP replacement;
    const char *label;
    BOOL installed;
} MBHookRecord;

static MBHookRecord MBRecords[MB_MAX_HOOKS];
static NSInteger MBRecordCount = 0;
static os_unfair_lock MBHookLock = OS_UNFAIR_LOCK_INIT;

static MBHookRecord *MBRecordFindLocked(Class cls, SEL sel) {
    for (NSInteger i = 0; i < MBRecordCount; i++) {
        if (MBRecords[i].cls == cls && MBRecords[i].sel == sel) return &MBRecords[i];
    }
    return NULL;
}

IMP MBHookSwizzle(Class cls, SEL sel, IMP replacement, const char *label) {
    if (cls == nil || sel == NULL) {
        MBLog(@"Hook FAILED: nil class or selector (%s)", label ?: "?");
        return NULL;
    }
    os_unfair_lock_lock(&MBHookLock);

    // 幂等保护：重复安装同一 (cls, sel) 直接返回已保存的 original。
    MBHookRecord *existing = MBRecordFindLocked(cls, sel);
    if (existing != NULL && existing->installed) {
        IMP cached = existing->original;
        os_unfair_lock_unlock(&MBHookLock);
        MBLogVerbose(@"Hook already installed, reusing (%s)", label ?: "?");
        return cached;
    }

    // 沿 superclass 链查找实际实现该方法（并执行替换）的类。
    Class implementationClass = nil;
    Method method = nil;
    for (Class c = cls; c != nil && c != [NSObject class]; c = class_getSuperclass(c)) {
        method = class_getInstanceMethod(c, sel);
        if (method != NULL) { implementationClass = c; break; }
    }
    if (method == NULL) {
        os_unfair_lock_unlock(&MBHookLock);
        MBLog(@"Hook FAILED: no implementation of %@ on %@ hierarchy (%s)",
              NSStringFromSelector(sel), NSStringFromClass(cls), label ?: "?");
        return NULL;
    }

    if (MBRecordCount >= MB_MAX_HOOKS) {
        os_unfair_lock_unlock(&MBHookLock);
        MBLog(@"Hook FAILED: record table full (%s)", label ?: "?");
        return NULL;
    }

    IMP original = method_getImplementation(method);
    MBHookRecord *record = &MBRecords[MBRecordCount++];
    record->cls = cls;
    record->sel = sel;
    record->swizzledIn = implementationClass;
    record->original = original;
    record->replacement = replacement;
    record->label = label;
    record->installed = NO;

    method_setImplementation(method, replacement);
    record->installed = YES;

    os_unfair_lock_unlock(&MBHookLock);
    MBLogVerbose(@"Hook installed: %s in %@ (%@)",
                 label ?: "?", NSStringFromClass(implementationClass), NSStringFromSelector(sel));
    return original;
}

IMP MBHookOriginalIMP(Class cls, SEL sel) {
    os_unfair_lock_lock(&MBHookLock);
    MBHookRecord *record = MBRecordFindLocked(cls, sel);
    IMP original = (record != NULL) ? record->original : NULL;
    os_unfair_lock_unlock(&MBHookLock);
    return original;
}

NSInteger MBHookInstalledCount(void) {
    os_unfair_lock_lock(&MBHookLock);
    NSInteger count = 0;
    for (NSInteger i = 0; i < MBRecordCount; i++) {
        if (MBRecords[i].installed) count++;
    }
    os_unfair_lock_unlock(&MBHookLock);
    return count;
}

NSInteger MBHookRecordCount(void) {
    os_unfair_lock_lock(&MBHookLock);
    NSInteger count = MBRecordCount;
    os_unfair_lock_unlock(&MBHookLock);
    return count;
}

NSArray<NSDictionary<NSString *, id> *> *MBHookStatusReport(void) {
    os_unfair_lock_lock(&MBHookLock);
    NSMutableArray *report = [NSMutableArray array];
    for (NSInteger i = 0; i < MBRecordCount; i++) {
        [report addObject:@{
            @"label": MBRecords[i].label ? [NSString stringWithUTF8String:MBRecords[i].label] : @"?",
            @"className": MBRecords[i].swizzledIn ? NSStringFromClass(MBRecords[i].swizzledIn) : @"?",
            @"selector": NSStringFromSelector(MBRecords[i].sel),
            @"installed": @(MBRecords[i].installed),
            @"swizzledIn": MBRecords[i].swizzledIn ? NSStringFromClass(MBRecords[i].swizzledIn) : @"?",
        }];
    }
    os_unfair_lock_unlock(&MBHookLock);
    return report;
}
