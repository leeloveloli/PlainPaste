#!/bin/bash
# PlainPaste 构建脚本：把 Sources/main.swift 编译打包成可双击的 .app
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/build/PlainPaste.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> 编译 Swift 源码（通用二进制：arm64 + x86_64）"
for ARCH in arm64 x86_64; do
  xcrun swiftc \
    -O \
    -swift-version 5 \
    -target "$ARCH-apple-macosx13.0" \
    -framework AppKit \
    -o "$APP/Contents/MacOS/PlainPaste.$ARCH" \
    "$ROOT/Sources/main.swift" \
    "$ROOT/Sources/Core.swift" \
    "$ROOT/Sources/SelfTest.swift"
done
lipo -create \
  "$APP/Contents/MacOS/PlainPaste.arm64" \
  "$APP/Contents/MacOS/PlainPaste.x86_64" \
  -output "$APP/Contents/MacOS/PlainPaste"
rm -f "$APP/Contents/MacOS/PlainPaste.arm64" "$APP/Contents/MacOS/PlainPaste.x86_64"
lipo -info "$APP/Contents/MacOS/PlainPaste"

echo "==> 写入 Info.plist"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

echo "==> ad-hoc 签名（让权限与身份稳定，避免每次重编被当成新程序）"
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "   （签名跳过，不影响本地运行）"

echo "==> 完成：$APP"
echo "   直接双击运行，或执行：open '$APP'"
