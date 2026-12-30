# MotionBlock — Theos Makefile
# 目标环境: TrollStore + TrollFools 逐 App 注入（无需越狱 / 无需 CydiaSubstrate）
#
# 构建:
#   make                 # 构建 arm64 + arm64e
#   make FINALPACKAGE=1  # 发布构建（strip）
#   make clean
#
# 产物: .theos/obj/MotionBlock.dylib（多架构 fat binary；
#       各架构单独切片位于 .theos/obj/arm64/ 与 .theos/obj/arm64e/）
#
# 注意: 交付物名称 MotionBlock.dylib 与 libMotionBlock.dylib 等价，
#       如需 lib 前缀请将 LIBRARY_NAME 改为 libMotionBlock（见 README §编译）。

TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e
export THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = MotionBlock

MotionBlock_FILES := $(wildcard Sources/*.m)
MotionBlock_FILES += $(wildcard Tests/*.m)
# 说明: Sources/MBEntry.m 已包含在上面的 Sources/*.m wildcard 中，不再重复列出。

MotionBlock_CFLAGS := -fobjc-arc -fmodules -Wno-deprecated-declarations -ISources -ITests
MotionBlock_FRAMEWORKS := Foundation UIKit CoreMotion

include $(THEOS)/makefiles/library.mk
