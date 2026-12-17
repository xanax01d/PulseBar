#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SDK_PATH="$(xcrun --show-sdk-path)"
BUILD_DIR="$ROOT_DIR/build"
OBJ_DIR="$BUILD_DIR/obj"
APP_DIR="$BUILD_DIR/PulseBar.app"

rm -rf "$OBJ_DIR" "$APP_DIR"
mkdir -p "$OBJ_DIR" "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

# 1. Compile ObjC TouchBar & Hardware bridge
clang -fobjc-arc -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
    -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
    -c "$ROOT_DIR/Sources/TouchBarBridge/TouchBarBridge.m" \
    -o "$OBJ_DIR/TouchBarBridge.o"

clang -fobjc-arc -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
    -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
    -c "$ROOT_DIR/Sources/TouchBarBridge/HardwareSensors.m" \
    -o "$OBJ_DIR/HardwareSensors.o"

clang -fobjc-arc -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
    -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
    -c "$ROOT_DIR/Sources/TouchBarBridge/MediaRemoteBridge.m" \
    -o "$OBJ_DIR/MediaRemoteBridge.o"

clang -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
    -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
    -c "$ROOT_DIR/Sources/TouchBarBridge/SystemAudioTapBridge.m" \
    -o "$OBJ_DIR/SystemAudioTapBridge.o"

clang -fobjc-arc -isysroot "$SDK_PATH" -mmacosx-version-min=13.0 \
    -I"$ROOT_DIR/Sources/TouchBarBridge/include" \
    -c "$ROOT_DIR/Sources/TouchBarBridge/HapticActuatorBridge.m" \
    -o "$OBJ_DIR/HapticActuatorBridge.o"

# 2. Collect all Swift sources
SWIFT_FILES=()
while IFS= read -r -d '' file; do
    SWIFT_FILES+=("$file")
done < <(find "$ROOT_DIR/Sources/PulseBar" -name '*.swift' -print0)

# 3. Compile & link Swift + ObjC into app executable
swiftc \
    -sdk "$SDK_PATH" \
    -target x86_64-apple-macosx13.0 \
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
    "$OBJ_DIR/TouchBarBridge.o" \
    "$OBJ_DIR/HardwareSensors.o" \
    "$OBJ_DIR/MediaRemoteBridge.o" \
    "$OBJ_DIR/SystemAudioTapBridge.o" \
    "$OBJ_DIR/HapticActuatorBridge.o" \
    -o "$APP_DIR/Contents/MacOS/PulseBar"

# 4. Copy Info.plist, AppIcon & sign with persistent local dev cert (fallback to ad-hoc)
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

echo "Built: $APP_DIR"
