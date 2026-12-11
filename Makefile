TARGET := iphone:clang:latest:15.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = VP4ModMenu
VP4ModMenu_FILES = VP4ModMenu.mm
VP4ModMenu_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore
VP4ModMenu_CFLAGS = -fobjc-arc -std=c++17 -O2 -Wall

include $(THEOS_MAKE_PATH)/tweak.mk
