#!/bin/zsh
# Makes the public download: dist/Sage.dmg, and dist/Sage-engine.zip for people who build from source.
set -e
cd "$(dirname "$0")"
RELEASE=1 ./build.sh --no-install
rm -rf dist/disk dist/Sage.dmg; mkdir -p dist/disk
cp -Rc build/Sage.app dist/disk/; ln -s /Applications dist/disk/Applications; cp Engine/model/SUPERTONIC-LICENSE "dist/disk/Voice licence.txt"
hdiutil create -quiet -volname Sage -srcfolder dist/disk -format UDZO dist/Sage.dmg; rm -rf dist/disk
# The engine rarely changes. Delete the zip to remake it, then update SUM in get-engine.sh.
[ -f dist/Sage-engine.zip ] || (cd Engine && zip -qrX ../dist/Sage-engine.zip libonnxruntime.1.dylib llama model ONNXRUNTIME-LICENSE ThirdPartyNotices.txt -x '*.DS_Store')
ls -lh dist; shasum -a 256 dist/*.dmg dist/*.zip
