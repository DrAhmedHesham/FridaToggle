TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = FridaToggle
FridaToggle_BUNDLE_EXTENSION = bundle
FridaToggle_FILES = FridaToggle.m
FridaToggle_CFLAGS = -fobjc-arc
FridaToggle_FRAMEWORKS = UIKit
FridaToggle_PRIVATE_FRAMEWORKS = ControlCenterUIKit
FridaToggle_INSTALL_PATH = /Library/ControlCenter/Bundles

include $(THEOS_MAKE_PATH)/bundle.mk

SUBPROJECTS += fridactl
include $(THEOS_MAKE_PATH)/aggregate.mk
