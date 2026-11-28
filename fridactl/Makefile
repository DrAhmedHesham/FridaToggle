TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TOOL_NAME = fridactl
fridactl_FILES = main.m
fridactl_CFLAGS = -fobjc-arc
fridactl_CODESIGN_FLAGS = -Sentitlements.plist
fridactl_INSTALL_PATH = /usr/libexec

include $(THEOS_MAKE_PATH)/tool.mk
