#!/bin/sh
# swift test のラッパー。
# Command Line Tools のみの環境では SwiftPM が Swift Testing の検索パスと rpath を足さないため補う。
set -eu

cd "$(dirname "$0")/.."

if xcrun --find xcodebuild >/dev/null 2>&1; then
    exec swift test "$@"
fi

dev="$(xcode-select -p)/Library/Developer"
exec swift test \
    -Xswiftc -F -Xswiftc "$dev/Frameworks" \
    -Xlinker -rpath -Xlinker "$dev/Frameworks" \
    -Xlinker -rpath -Xlinker "$dev/usr/lib" \
    "$@"
