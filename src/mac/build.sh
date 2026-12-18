#!/bin/bash
# ==============================================================================
#  Builds ClipType.app, a universal menu bar app.
#
#  No Xcode project: one Swift file, a hand-written Info.plist, swiftc and
#  lipo. Runs on an Apple Silicon machine and cross-compiles the Intel slice,
#  so it does not depend on an Intel runner being available.
#
#  Usage:  ./build.sh                    universal (arm64 + x86_64)
#          ARCHS=arm64 ./build.sh          single architecture
#          OUT_DIR=build ./build.sh        where to put the results
#
#  Output: build/ClipType.app and build/ClipType-macOS-universal.zip
# ==============================================================================

set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"

APP_NAME="ClipType"
VERSION="2.1.0"
MIN_MACOS="11.0"
ARCHS="${ARCHS:-arm64 x86_64}"
BUILD_DIR="${OUT_DIR:-$HERE/build}"
APP="$BUILD_DIR/$APP_NAME.app"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

SLICES=()
for arch in $ARCHS; do
    echo "Compiling for $arch..."
    out="$BUILD_DIR/$APP_NAME-$arch"
    xcrun swiftc \
        -O \
        -swift-version 5 \
        -target "$arch-apple-macos$MIN_MACOS" \
        -framework AppKit \
        -framework Carbon \
        -framework ApplicationServices \
        -o "$out" \
        main.swift
    SLICES+=("$out")
done

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [ "${#SLICES[@]}" -gt 1 ]; then
    echo "Combining slices into a universal binary..."
    lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/$APP_NAME"
else
    cp "${SLICES[0]}" "$APP/Contents/MacOS/$APP_NAME"
fi
chmod 755 "$APP/Contents/MacOS/$APP_NAME"

cp Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Ad-hoc signature: enough for the app to run on the machine that built it and
# on any Mac where the user allows it. Not notarised: that needs a Developer ID
# certificate, which is a separate decision.
codesign --force --sign - --timestamp=none "$APP" >/dev/null
codesign --verify --verbose=2 "$APP" 2>&1 | sed 's/^/  /'

echo "Built $APP"
lipo -info "$APP/Contents/MacOS/$APP_NAME"

ZIP="$BUILD_DIR/$APP_NAME-macOS-universal.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
echo "Packaged $ZIP"
