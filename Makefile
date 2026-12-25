# ============================================================
#  UnlockProPainuzz – Makefile
# ============================================================

# SDK + deployment target
TARGET := iphone:clang:latest:14.0

# Kiến trúc CPU – chạy được iPhone 5s → iPhone 16
ARCHS = arm64 arm64e

# Tên tweak phải khớp với file .m
TWEAK_NAME = UnlockProPainuzz

# Mã nguồn
UnlockProPainuzz_FILES = UnlockProPainuzz.m

# Framework link
UnlockProPainuzz_FRAMEWORKS = UIKit Foundation

# Cờ biên dịch
UnlockProPainuzz_CFLAGS = -fobjc-arc \
                          -Wno-deprecated-declarations \
                          -Wno-unused-function \
                          -Wno-unused-variable

# App sẽ kill sau khi cài (tùy chọn – bỏ nếu không cần)
INSTALL_TARGET_PROCESSES = VideoStar

# ============================================================
include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	@install.exec "killall -9 VideoStar" 2>/dev/null || true
