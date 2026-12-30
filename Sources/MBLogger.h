#import <Foundation/Foundation.h>

/// 详细日志开关：仅当环境变量 MOTIONBLOCK_VERBOSE=1 时输出。
/// 使用 dispatch_once 缓存，进程生命周期内只读一次。
BOOL MBVerboseEnabled(void);

/// 关键生命周期日志（始终输出）。格式：[MotionBlock] ...
void MBLog(NSString *format, ...);

/// 详细日志（仅 verbose 开启时输出）。格式：[MotionBlock][verbose] ...
void MBLogVerbose(NSString *format, ...);
