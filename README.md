# MotionBlock 1.0

iOS 运动传感器屏蔽插件 —— 让注入的第三方 App 读到**恒定零值**的运动数据，
并拦截“摇一摇”事件。目标环境：**iPhone 13 Pro / iOS 17.0 / TrollStore + TrollFools**。

- 构建：Theos（Objective-C，纯 Runtime swizzle，无 CydiaSubstrate/Logos 运行时依赖）
- 产物：`MotionBlock.dylib`（arm64 + arm64e 多架构）
- 最低部署版本：iOS 15.0

---

## 1. 屏蔽策略：A / B / C 三类的区分

| 类别 | 含义 | 本插件 |
|---|---|---|
| A | 返回 nil / 停止更新 | 仅在原始 IMP 缺失时的安全降级路径 |
| **B** | **返回恒定零值** | **主策略**（规格 §12 的目标） |
| C | 完全阻断传感器访问（start 直接失效） | 未采用（避免 App 因 start 失败走异常分支） |

实现 B 的关键决策：**不 hook manager 的数据流开关，而是 hook 数据对象本体的 getter**。
`CMMotionManager` 无论同步 getter 还是异步 handler，拿到的都是
`CMAccelerometerData` / `CMGyroData` / `CMDeviceMotion` / `CMMagnetometerData` /
`CMAttitude` 对象；把这些对象的 `acceleration`、`rotationRate`、`gravity`、
`userAcceleration`、`magneticField`、`roll`、`pitch`、`yaw`、`quaternion`
全部 swizzle 为恒定零值后，**所有读取路径（同步 / 异步 / 多实例 / 未来私有子类）
天然满足零值规则**，不存在漏网的回调。manager 层 hook 仅用于：

- 异步 handler 包装时再次确认归零（双保险）；
- 详细日志（`MOTIONBLOCK_VERBOSE=1`）观察哪些 App 调了什么；
- 运行时类名探测（发现私有子类时补 swizzle，见 §4）。

语义说明：`isAccelerometerActive` 等标志**保持原样**（传感器照常 active，
只是数据恒为零）。这是刻意的 B 类语义——很多 App 用 active 标志决定 UI 状态，
若强行返回 NO 会改变 App 行为分支。

## 2. 零值总表

| 数据对象 | 字段 | 值 |
|---|---|---|
| CMAccelerometerData | acceleration x/y/z | 0 |
| CMGyroData | rotationRate x/y/z | 0 |
| CMMagnetometerData | magneticField x/y/z | 0 |
| CMDeviceMotion | userAcceleration / gravity / rotationRate / magneticField 各 xyz | 0 |
| CMDeviceMotion.attitude | roll / pitch / yaw | 0 |
| CMAttitude | roll / pitch / yaw | 0 |
| CMAttitude | quaternion | (0, 0, 0, 1) |
| UIResponder/UIWindow | UIEventSubtypeMotionShake 事件 | 吞掉不派发 |

## 3. 架构与模块

```
MotionBlock/
├── Makefile                 Theos library.mk，arm64+arm64e，iOS 15.0
├── control / MotionBlock.plist
├── Sources/
│   ├── MBLogger.h/.m        [MotionBlock] 前缀日志；MOTIONBLOCK_VERBOSE=1 开详细日志
│   ├── MBHookManager.h/.m   swizzle 基元：找实现类、存原始 IMP、幂等、失败降级
│   ├── MBMotionData.h/.m    第 2 层：11 个数据对象 getter 归零 + 私有子类探测补 hook
│   ├── MBMotionManager.h/.m 第 1/3 层：CMMotionManager 13 个入口（4 透传 start、
│   │                         4 同步 getter 归零、5 异步 handler 包装归零）
│   ├── MBShakeHook.h/.m     第 4 层：UIResponder motion* 三方法 + UIWindow sendEvent 双道拦截
│   └── MBEntry.m            __attribute__((constructor)) 入口，诚实日志 + 自检调度
└── Tests/
    ├── MBSelfTest.h/.m      环境变量自检编排 + 合成 shake 事件测试
    ├── AccelerometerTest / GyroscopeTest / DeviceMotionTest（同步+异步双通道校验）
    └── MotionTestApp/       可视化测试 App（Xcode 工程，实时显示各传感器值）
```

### 为什么不用 Logos / Theos %hook

TrollFools 注入时确实可以自带 CydiaSubstrate（`Inject.swift` 会把匹配
LC_LOAD_DYLIB 重写为 `@executable_path/Frameworks/CydiaSubstrate.framework`），
但纯 Runtime `method_setImplementation` swizzle：

1. **零依赖** —— 不需要 substrate 在目标 App 进程里成功初始化，注入失败面最小；
2. 本项目全部是“整方法替换”场景，用不到 `%hook` 的 around/original 语法糖；
3. 原始 IMP 由 `MBHookManager` 显式保存（类簇方法先沿 superclass 链找实现类），
   重复初始化幂等，失败时该条目记录为未安装并如实输出日志，不中断其余安装。

## 4. 运行时类 / 私有子类处理

CoreMotion 内部存在私有子类（如 `CMDeviceMotion` 的内部变体）。`MBMotionData`
在每次拿到数据对象时（`MBEnsureRuntimeClassZeroed`）检查其真实 class：

- 若 class 已被 swizzle 过 → 直接返回（seen-classes 缓存，O(1)）；
- 若是新类 → 对其逐个 swizzle getter 后返回（上限 64 个类，防异常场景膨胀）；
- 因此即使 App 拿到的是私有子类实例，同样归零。

## 5. 编译（macOS + Theos）

```bash
# 前置: Xcode Command Line Tools + Theos + iOS SDK
git clone --recursive https://github.com/theos/theos.git ~/theos
export THEOS=~/theos
# iOS SDK 可用 theos-sdks 或 Xcode 内置 SDK

cd MotionBlock
make                # arm64 + arm64e
make FINALPACKAGE=1 # 发布构建
make clean
```

产物：`.theos/obj/MotionBlock.dylib`（fat binary，含 arm64 与 arm64e 切片）。
如需 `libMotionBlock.dylib` 命名，把 Makefile 的 `LIBRARY_NAME` 改为
`libMotionBlock` 即可，注入用法不变。

### 注入前检查目标 App 架构（规格 §2 要求）

```bash
# 从 IPA 或 Payload 里取可执行文件
lipo -info AppName          # 期望: arm64（或 arm64 arm64e / fat）
otool -l AppName | grep -A3 LC_BUILD_VERSION   # 查看最低系统版本
```

- dylib 同时含 arm64 与 arm64e，arm64-only 或 arm64e 目标 App 都能加载；
- 若目标 App 是 **加密（FairPlay）+ 仅 arm64e** 的极端情况，优先用 TrollFools
  的 `--weak` 选项或确认 TrollStore 的 CoreTrust 绕过已生效。

## 6. TrollFools 注入

1. 把 `MotionBlock.dylib` 传到手机（AirDrop / 文件 App / 网页下载均可）。
2. 打开 TrollFools → 选择目标 App → 添加 dylib → 注入。
3. TrollFools 会：把 dylib 拷入 App 的 Frameworks 目录、插入 LC_LOAD_DYLIB、
   重签名（applyCoreTrustBypass）。**逐 App 注入**：每个想屏蔽的 App 都要注一次。
4. 重新启动目标 App。

CLI 等价命令（TrollFools 自带 CLI 时）：

```bash
trollfools-cli inject <bundleid> -p MotionBlock.dylib
# 加密 Mach-O 加载失败时: trollfools-cli inject <bundleid> -p MotionBlock.dylib --weak
```

### 验证注入成功

给目标 App 设置环境变量 `MOTIONBLOCK_VERBOSE=1` 后启动，
在 Console.app / syslog 中过滤 `MotionBlock` 应看到：

```
[MotionBlock] Loaded
[MotionBlock] Bundle ID: com.example.app
[MotionBlock] iOS 17.0
[MotionBlock] Motion Data: 11/11 hooks Installed
[MotionBlock] CoreMotion Hook Installed (13/13)
[MotionBlock] Shake Hook Installed (4/4)
[MotionBlock] Motion Data Blocked — zero-value mode (B)
```

任何一层失败会输出 `PARTIAL` 与缺失计数，不虚报成功。

## 7. 测试

### 7.1 内置自检（注入任意 App 均可用）

给目标 App 设置环境变量 `MOTIONBLOCK_SELFTEST=1`，启动后 1 秒自动运行：

- T03/T04/T05：同步轮询 + 异步 handler 双通道校验加速度/陀螺仪/DeviceMotion 全零；
- T07：磁力计全零；T06：attitude roll/pitch/yaw=0、quaternion=(0,0,0,1)；
- T09：合成 UIEvent 验证——shake(256) 被吞、非 shake(1000) 正常透传；
- 结果输出 `Self-test PASS` / `FAIL`，同时 T01/T02 由 Loaded 日志确认。

### 7.2 可视化测试 App

`Tests/MotionTestApp/` 是独立 Xcode 工程（Xcode 16 / objectVersion 56）：

1. 用 Xcode 打开 `Tests/MotionTestApp/project.pbxproj`（已含 Sources 与 Tests
   两个文件系统同步组，无需手工拖文件）；
2. 签名后安装到 iPhone 13 Pro；
3. 先用 TrollFools 给它注入 MotionBlock.dylib；
4. 屏幕实时显示 g / userAcceleration / rotationRate / magneticField / attitude
   数值与 shakeCount：注入后应恒为 0，晃动手机 shakeCount 不增长；
5. 点击屏幕任意处 touchCount +1（T10：触摸不受影响）。

### 7.3 验收矩阵

见 `docs/测试报告.md`（T01–T12，标注每项的验证方式与当前状态）。

## 8. 功能边界（规格 §8）

**支持**：CMMotionManager 加速度计 / 陀螺仪 / DeviceMotion / 磁力计（同步 + 异步）、
UIKit 摇一摇事件。

**不支持 / 不承诺**：

- CMPedometer 计步（走独立传感器通道，不经过上述数据对象）；
- CMAltimeter 气压计；
- CMSensorRecorder 记录；
- 私有 IOKit / sensorhostd 直连路径（App 绕过 CoreMotion 直接开 IOService 时无法拦截）；
- 未注入的进程、App Extension（需单独注入）、独立 WebKit 内容子进程
  （WKWebView 内的 `deviceorientation` 事件由 WebContent 进程产生，需在网页侧另测）；
- JavaScript 层 `DeviceMotionEvent`（同上，属 WebKit 子进程边界，第一版不覆盖）。

**不得宣传为系统级所有传感器关闭** —— 本插件只作用于被注入 App 进程内的
公开 CoreMotion API 读取结果与 UIKit 摇一摇派发。

## 9. 已知限制

1. 异步 handler 包装依赖 hook 到 `start*ToQueue:withHandler:` 的公开 selector；
   若某 App 使用更底层的私有 start 变体，其数据对象仍会被第 2 层归零
   （对象 getter 是最终兜底），但 manager 层不会记录 verbose 日志。
2. `quaternion` 返回 `(0,0,0,1)`：这是单位四元数中代表“无旋转”的标准值；
   若写成 `(0,0,0,0)` 反而不是合法旋转。规格 §4.2 表格已明确该值。
3. 自检与测试代码编译进正式 dylib（体积 +~20KB），由环境变量触发，不影响正常运行。
4. 在 arm64-only 目标 App 上注入时加载的是 dylib 的 arm64 切片，
   实测无差异。

## 10. 回滚

- TrollFools 中对目标 App 选择 **还原（Restore / 卸载注入）**，即恢复原 Mach-O，
  App 回到原始行为（T12 验证项）；
- dylib 本身不影响系统与其他 App，删除文件即可；
- 无需重启设备，重新注入/还原即可切换状态。
