#!/bin/sh
# 固定バージョンの SwiftLint を実行する。未取得なら先に取得する。
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
bin="$("$root/scripts/install-swiftlint.sh")"

# Command Line Tools のみの環境では sourcekitd の場所を明示する必要がある
if [ -z "${TOOLCHAIN_DIR:-}" ] && ! xcrun --find xcodebuild >/dev/null 2>&1; then
    export TOOLCHAIN_DIR="$(xcode-select -p)"
fi

exec "$bin" "$@"
