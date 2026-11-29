#!/bin/sh
# SwiftLint の portable バイナリを .tools/ に取得する。
# Homebrew 版は Xcode 本体を要求するため、Command Line Tools だけの環境でも動くこちらを使う。
set -eu

VERSION="0.65.1"
SHA256="c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0"

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="$root/.tools/swiftlint-$VERSION"
bin="$dest/swiftlint"

if [ -x "$bin" ]; then
    echo "$bin"
    exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

curl -fsSL -o "$tmp/swiftlint.zip" \
    "https://github.com/realm/SwiftLint/releases/download/$VERSION/portable_swiftlint.zip"
echo "$SHA256  $tmp/swiftlint.zip" | shasum -a 256 -c - >/dev/null
unzip -q "$tmp/swiftlint.zip" swiftlint -d "$tmp"

mkdir -p "$dest"
mv "$tmp/swiftlint" "$bin"
chmod +x "$bin"
echo "$bin"
