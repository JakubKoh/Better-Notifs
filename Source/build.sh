#!/bin/bash
set -eu
cd "$(dirname "$0")"
out="../Better Notifs.app/Contents"
mkdir -p "$out/MacOS" "$out/Resources"
cp Info.plist "$out/"
cp ../LICENSE "$out/Resources/"
cp -R "../Browser Extension" "$out/Resources/"
cp -R Animations "$out/Resources/"
export MACOSX_DEPLOYMENT_TARGET=13.0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/Better Notifs.iconset"
swift icon.swift "$tmp/Better Notifs.iconset"
iconutil -c icns "$tmp/Better Notifs.iconset" -o "$out/Resources/Tangerine.icns"
rustc --test engine.rs -o "$tmp/tests"
"$tmp/tests"
rustc -O engine.rs -o "$out/MacOS/bn-bridge"
rustc -O -Awarnings --crate-type staticlib engine.rs -o "$tmp/libengine.a"
swiftc -swift-version 5 -target arm64-apple-macosx13.0 main.swift Media.swift Spectrum.swift AppleMusic.swift Activity.swift Setup.swift Visibility.swift "$tmp/libengine.a" -o "$out/MacOS/Better Notifs"
codesign --force --sign - "$out/MacOS/bn-bridge"
codesign --force --sign - "../Better Notifs.app"
