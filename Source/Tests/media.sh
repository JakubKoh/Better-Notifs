#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
rustc -O -Awarnings --crate-type staticlib engine.rs -o "$tmp/libengine.a"
swiftc -D MEDIA_TESTS -swift-version 5 main.swift Media.swift Spectrum.swift AppleMusic.swift Activity.swift Setup.swift Visibility.swift Tests/MediaTests.swift "$tmp/libengine.a" -o "$tmp/check"
"$tmp/check" "$@"
