#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SDK_PATH="$(xcrun --show-sdk-path)"
BUILD_DIR="$ROOT_DIR/build"
OBJ_DIR="$BUILD_DIR/obj"
APP_DIR="$BUILD_DIR/PulseBar.app"
TARGET_ARCH="${TARGET_ARCH:-$(uname -m)}"

rm -rf "$OBJ_DIR" "$APP_DIR"
mkdir -p "$OBJ_DIR" "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

# Collect all Swift sources once
SWIFT_FILES=()
while IFS= read -r -d '' file; do
    SWIFT_FILES+=("$file")
done < <(find "$ROOT_DIR/Sources/PulseBar" -name '*.swift' -print0)

compile_arch() {
    local ARCH="$1"
    local OUT_BIN="$2"
    local ARCH_OBJ="$OBJ_DIR/$ARCH"
    mkdir -p "$ARCH_OBJ"

    echo "Compiling PulseBar for $ARCH..."

    clang -arch "$ARCH" -fobjc-arc -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
        -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
        -c "$ROOT_DIR/Sources/TouchBarBridge/TouchBarBridge.m" \
        -o "$ARCH_OBJ/TouchBarBridge.o"

    clang -arch "$ARCH" -fobjc-arc -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
        -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
        -c "$ROOT_DIR/Sources/TouchBarBridge/HardwareSensors.m" \
        -o "$ARCH_OBJ/HardwareSensors.o"

    clang -arch "$ARCH" -fobjc-arc -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
        -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
        -c "$ROOT_DIR/Sources/TouchBarBridge/MediaRemoteBridge.m" \
        -o "$ARCH_OBJ/MediaRemoteBridge.o"

    clang -arch "$ARCH" -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
        -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
        -c "$ROOT_DIR/Sources/TouchBarBridge/SystemAudioTapBridge.m" \
        -o "$ARCH_OBJ/SystemAudioTapBridge.o"

    clang -arch "$ARCH" -fobjc-arc -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
        -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
        -c "$ROOT_DIR/Sources/TouchBarBridge/HapticActuatorBridge.m" \
        -o "$ARCH_OBJ/HapticActuatorBridge.o"

    swiftc \
        -sdk "$SDK_PATH" \
        -target "${ARCH}-apple-macosx13.0" \
        -import-objc-header "$ROOT_DIR/Sources/TouchBarBridge/include/TouchBarBridge.h" \
        -framework AppKit \
        -framework SwiftUI \
        -framework IOKit \
        -framework CoreAudio \
        -framework AudioToolbox \
        -framework Network \
        -framework Carbon \
        -framework CoreWLAN \
        -framework AVFoundation \
        -framework Accelerate \
        -framework ScreenCaptureKit \
        -framework CoreMedia \
        -framework CoreMediaIO \
        -framework CoreMIDI \
        -O \
        "${SWIFT_FILES[@]}" \
        "$ARCH_OBJ/TouchBarBridge.o" \
        "$ARCH_OBJ/HardwareSensors.o" \
        "$ARCH_OBJ/MediaRemoteBridge.o" \
        "$ARCH_OBJ/SystemAudioTapBridge.o" \
        "$ARCH_OBJ/HapticActuatorBridge.o" \
        -o "$OUT_BIN"
}

if [ "$TARGET_ARCH" = "universal" ]; then
    compile_arch "x86_64" "$OBJ_DIR/PulseBar_x86_64"
    compile_arch "arm64" "$OBJ_DIR/PulseBar_arm64"
    lipo -create -output "$APP_DIR/Contents/MacOS/PulseBar" \
        "$OBJ_DIR/PulseBar_x86_64" "$OBJ_DIR/PulseBar_arm64"
else
    compile_arch "$TARGET_ARCH" "$APP_DIR/Contents/MacOS/PulseBar"
fi

# Copy Info.plist, resources & sign with persistent local dev cert (fallback to ad-hoc)
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
if [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi
if [ -f "$ROOT_DIR/Resources/alien_dance.gif" ]; then
    cp "$ROOT_DIR/Resources/alien_dance.gif" "$APP_DIR/Contents/Resources/alien_dance.gif"
fi
if [ -d "$ROOT_DIR/Resources/Fonts" ]; then
    cp -R "$ROOT_DIR/Resources/Fonts" "$APP_DIR/Contents/Resources/"
fi
if [ -d "$ROOT_DIR/Resources/Memes" ]; then
    cp -R "$ROOT_DIR/Resources/Memes" "$APP_DIR/Contents/Resources/"
fi
if security find-identity -v -p codesigning | grep -q "PulseBar Local Dev"; then
    codesign --force --deep --sign "PulseBar Local Dev" "$APP_DIR"
else
    codesign --force --deep --sign - "$APP_DIR"
fi

echo "Built ($TARGET_ARCH): $APP_DIR"
