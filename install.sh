#!/bin/bash
# PlainPaste 一键安装：编译 → 装到 ~/Applications → 配好开机自启 → 立刻启动
# 用法：bash install.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/Applications/PlainPaste.app"
PLIST="$HOME/Library/LaunchAgents/com.lee.plainpaste.plist"
BIN_NAME="PlainPaste.app/Contents/MacOS/PlainPaste"

echo "==> 1/6 编译"
bash "$ROOT/build.sh" | tail -2

echo "==> 2/6 停掉正在运行的旧实例"
pkill -f "$BIN_NAME" 2>/dev/null || true
sleep 1

echo "==> 3/6 安装到 $DEST"
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$ROOT/build/PlainPaste.app" "$DEST"

# 让系统"认识"这个 app —— 防重复启动的功能依赖它
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREG" ]; then
  "$LSREG" -f "$DEST" >/dev/null 2>&1 || true
fi

echo "==> 4/6 写入开机自启配置"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>com.lee.plainpaste</string>
	<key>ProgramArguments</key>
	<array>
		<string>$DEST/Contents/MacOS/PlainPaste</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<false/>
	<key>ProcessType</key>
	<string>Interactive</string>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
</dict>
</plist>
PLIST_EOF

echo "==> 5/6 生效（先卸载再加载，避免残留）"
launchctl bootout "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 \
  || launchctl load -w "$PLIST" >/dev/null 2>&1 \
  || echo "   （launchctl 加载失败，可以稍后手动双击 app 运行）"
sleep 2

echo "==> 6/6 检查运行状态"
if pgrep -f "$BIN_NAME" >/dev/null; then
  echo "   ✔ 正在运行（看菜单栏右上角那个纯文本图标）"
else
  echo "   ✘ 没跑起来，尝试直接启动"
  open "$DEST"
  sleep 2
  pgrep -f "$BIN_NAME" >/dev/null && echo "   ✔ 现在跑起来了" || echo "   ✘ 仍未启动，请看 ~/Library/Logs/PlainPaste.log"
fi

echo ""
echo "完成。日常使用：直接复制，粘贴时按 Cmd+V 即可（不带格式）。"
echo "菜单栏图标：点它可以暂停/恢复、撤销上一次净化、查看剪贴板构成。"
echo "卸载：bash $ROOT/uninstall.sh"
