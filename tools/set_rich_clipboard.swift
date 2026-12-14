// 测试辅助：往剪贴板里写一份"富文本"（HTML + RTF + 纯文本），
// 模拟"从飞书/网页复制"的效果，用来验证 PlainPaste 能否把格式剥掉。
//
// 用法：xcrun swift tools/set_rich_clipboard.swift [文字]
// 注意：RTF 段用的是 \ansi 编码，正文请用 ASCII，否则中文会乱码（这是 RTF 的特性，不是 bug）

import AppKit

let payload = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "TestSampleABC"

let pb = NSPasteboard.general
pb.clearContents()

// 1) 纯文本
pb.setString(payload, forType: .string)

// 2) HTML —— 带红色、大字号、加粗（格式足够显眼，便于判读）
let html = """
<html><head><meta charset="utf-8"></head><body>
<p style="color:#c0392b;font-size:24px"><b>\(payload)</b></p>
</body></html>
"""
pb.setData(html.data(using: .utf8)!, forType: .html)

// 3) RTF —— 同样带红色 + 加粗，确保不管应用挑哪一份都能看出"带格式"
let rtf = #"{\rtf1\ansi\deff0{\fonttbl{\f0 Helvetica;}}{\colortbl ;\red205\green39\blue41;}\f0\fs48\cf1\b "#
    + payload + "}"
pb.setData(rtf.data(using: .utf8)!, forType: .rtf)

print("已写入富文本剪贴板，类型：")
for t in pb.types ?? [] {
    print("  \(t.rawValue)  [\(pb.data(forType: t)?.count ?? 0) 字节]")
}
