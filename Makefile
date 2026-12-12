# Music: a music player for the iPod touch 4G (iOS 6.1.6, armv7). Gapless ALAC, EQ, Cover Flow, music videos.
# The home screen label is "Music"; the bundle is MusicPlayer.app so it never collides with Apple's own Music app.
# Build: make            Package: make package            Install over SSH: make package install

# Compile against the iOS 10.3 SDK, run on iOS 6.0+. The A4 is armv7 only.
TARGET := iphone:clang:10.3:6.0
ARCHS := armv7
INSTALL_TARGET_PROCESSES = MusicPlayer

# iOS 6's dpkg can't unpack lzma/xz/zstd .debs; gzip always works.
THEOS_PLATFORM_DEB_COMPRESSION_TYPE = gzip

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = MusicPlayer

MusicPlayer_FILES = $(wildcard Sources/*.m) $(wildcard Sources/Audio/*.m) $(wildcard Sources/UI/*.m)
MusicPlayer_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore AVFoundation AudioToolbox CoreMedia MediaPlayer Accelerate
MusicPlayer_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
# Theos' iOS 10.3 SDK stubs leave memcpy/memset out of libsystem_c.tbd; let dyld find them at runtime
# (on iOS 6 they live in libsystem_c, re-exported by libSystem).
MusicPlayer_LDFLAGS = -Wl,-U,_memcpy -Wl,-U,_memset
# ldid fakesign with a SHA-1 code directory: iOS 6's kernel predates SHA-256 signatures.
MusicPlayer_CODESIGN_FLAGS = -S -Hsha1

include $(THEOS_MAKE_PATH)/application.mk

# Refresh SpringBoard's icon cache so the app shows up on the home screen.
after-install::
	install.exec "su mobile -c uicache"
