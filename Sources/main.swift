import AppKit

// ---------------------------------------------------------------------------
// PlainPaste 入口
// 先看是不是命令行辅助模式（--dump / --sink-once / --selftest），是就跑完退出；
// 否则作为菜单栏常驻程序启动。
// ---------------------------------------------------------------------------

if runCLIModeIfNeeded() {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // 只出现在菜单栏，不占 Dock
app.run()
