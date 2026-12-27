#!/bin/zsh
# Builds Sage and installs it. Signed with your own certificate, so macOS remembers the permissions after a rebuild.
set -e
cd "$(dirname "$0")"
[ -f Engine/libonnxruntime.1.dylib ] && [ -d Engine/model/onnx ] && [ -f Engine/llama/llama-server ] || ./get-engine.sh
APP="build/Sage.app"; rm -rf build/Sage.app; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mkdir -p "$APP/Contents/Frameworks" build/obj
clang -O2 -target arm64-apple-macos26.0 -I Engine/include -c Engine/engine.c -o build/obj/engine.o
swiftc -O -swift-version 5 -target arm64-apple-macos26.0 -I Engine Sources/*.swift build/obj/engine.o Engine/libonnxruntime.1.dylib -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$APP/Contents/MacOS/Sage"
cp Engine/libonnxruntime.1.dylib "$APP/Contents/Frameworks/"; cp -Rc Engine/model "$APP/Contents/Resources/voice"; cp Engine/ONNXRUNTIME-LICENSE Engine/ThirdPartyNotices.txt LICENSE "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Helpers"; cp Engine/llama/llama-server Engine/llama/*.dylib "$APP/Contents/Helpers/"; cp Engine/llama/LICENSE "$APP/Contents/Resources/LLAMA-LICENSE"; cp Engine/QWEN-LICENSE "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/"
[ -z "$RELEASE" ] && [ -f .bundle-id ] && plutil -replace CFBundleIdentifier -string "$(cat .bundle-id)" "$APP/Contents/Info.plist"      # a private id for your own copy
[ -f build/AppIcon.icns ] || { swift Resources/make_icon.swift build/AppIcon.iconset; iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns; }
cp build/AppIcon.icns "$APP/Contents/Resources/"
ID=$(security find-identity -v -p codesigning | awk 'NR==1 && $2 ~ /^[0-9A-F]{40}$/ {print $2}')
[ -n "$RELEASE" ] && ID=-      # a certificate carries its owner's name, so public downloads never use one
codesign --force --sign "${ID:--}" "$APP/Contents/Frameworks/libonnxruntime.1.dylib" "$APP"/Contents/Helpers/*; codesign --force --sign "${ID:--}" "$APP"
[ "$1" = "--no-install" ] && exit 0
rm -rf /Applications/Sage.app; cp -Rc "$APP" /Applications/; echo "Installed: /Applications/Sage.app"
