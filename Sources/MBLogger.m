#import "MBLogger.h"

BOOL MBVerboseEnabled(void) {
    static BOOL enabled = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *value = [NSProcessInfo processInfo].environment[@"MOTIONBLOCK_VERBOSE"];
        if (value.length == 0 || [value isEqualToString:@"0"]) {
            enabled = NO;
        } else {
            enabled = YES;
        }
    });
    return enabled;
}

void MBLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[MotionBlock] %@", message);
}

void MBLogVerbose(NSString *format, ...) {
    if (!MBVerboseEnabled()) return;
    @autoreleasepool {
        va_list inner;
        va_start(inner, format);
        NSString *message = [[NSString alloc] initWithFormat:format arguments:inner];
        va_end(inner);
        NSLog(@"[MotionBlock][verbose] %@", message);
    }
}
