ARCHS = arm64
TARGET = iphone:clang:16.5:16.0

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = MapsPlus

MapsPlus_FILES = \
	Source/MapsPlus.m \
	Source/MPSettings.m \
	Source/MPDingPlayer.m \
	Source/MPTurnTracker.m \
	Source/MPSpeechHooks.m \
	Source/MPAdBlock.m \
	Source/MPOverlayUI.m \
	Source/MPSettingsViewController.m \
	Source/DingData.c

MapsPlus_CFLAGS = -fobjc-arc -Wall -Wextra -Wno-unused-parameter -ISource -DMP_VERSION=@\"$(MP_VERSION)\"
MapsPlus_FRAMEWORKS = Foundation UIKit CoreLocation AVFoundation AudioToolbox
MapsPlus_LDFLAGS = -install_name @rpath/MapsPlus.dylib

include $(THEOS)/makefiles/library.mk
