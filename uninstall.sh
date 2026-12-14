#!/bin/bash
# PlainPaste 卸载：停进程 → 移除开机自启 → 删除已安装的 app
# 保留源码目录和日志（日志在 ~/Library/Logs/PlainPaste.log，要删自己删）
set -euo pipefail

DEST="$HOME/Applications/PlainPaste.app"
PLIST="$HOME/Library/LaunchAgents/com.lee.plainpaste.plist"
BIN_NAME="PlainPaste.app/Contents/MacOS/PlainPaste"

echo "==> 1/4 停止运行中的实例"
pkill -f "$BIN_NAME" 2>/dev/null || true
sleep 1

echo "==> 2/4 移除开机自启"
launchctl bootout "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 \
  || launchctl unload -w "$PLIST" >/dev/null 2>&1 \
  || true
rm -f "$PLIST"

echo "==> 3/4 删除已安装的 app"
rm -rf "$DEST"

echo "==> 4/4 检查"
pgrep -f "$BIN_NAME" >/dev/null && echo "   仍有进程残留，请手动结束" || echo "   ✔ 已彻底停掉"
echo ""
echo "卸载完成。源码还在，想装回来跑：bash install.sh"
