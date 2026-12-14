// 端到端实证：模拟"应用里按 Cmd+V"，看粘进来的内容带不带格式。
//
// 做法：建一个富文本视图（NSTextView，与 WPS 的粘贴行为属同类），
// 让它自己去读剪贴板（不指定类型，就像真的按了 Cmd+V），
// 再看粘进来的文字上挂了哪些格式属性。
//
// 判读标准：出现"前景色"就是带格式粘进来了；只有字体、没有颜色 → 纯文本粘贴。
//
// 跑法：xcrun swift tools/test_paste_behavior.swift

import AppKit

// ---------- 第一段：剪贴板里"可供应用取用"的内容有哪些 ----------
let pb = NSPasteboard.general
print("=== 剪贴板可供应用取用的内容 ===")
print("  纯文本 : \(pb.string(forType: .string) != nil ? "有" : "无")")
print("  HTML   : \(pb.data(forType: .html) != nil ? "有" : "无")")
print("  RTF    : \(pb.data(forType: .rtf) != nil ? "有" : "无")")

// ---------- 第二段：真的执行一次粘贴 ----------
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
                      styleMask: [.titled], backing: .buffered, defer: false)
let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
tv.isRichText = true
window.contentView = tv
_ = window.makeFirstResponder(tv)
tv.setSelectedRange(NSRange(location: 0, length: 0))
tv.paste(nil)

guard let storage = tv.textStorage else {
    print("没有拿到文本存储")
    exit(1)
}

print("")
print("=== 粘贴结果 ===")
print("文字：\(storage.string)")
print("字符数：\(storage.length)")

guard storage.length > 0 else {
    print("结论：什么都没粘到 —— 测试无效，剪贴板可能是空的")
    exit(1)
}

let attrs = storage.attributes(at: 0, effectiveRange: nil)
print("首字符属性键：\(attrs.keys.map { $0.rawValue }.sorted())")

if let color = attrs[.foregroundColor] as? NSColor {
    print("  前景色 = \(color)")
}
if let font = attrs[.font] as? NSFont {
    print("  字体   = \(font.fontName) \(Int(font.pointSize))pt")
}
if let bg = attrs[.backgroundColor] as? NSColor {
    print("  背景色 = \(bg)")
}

// 判据要小心：NSTextView 即使粘纯文本，也会挂上"默认前景色"和"默认字体"。
// 所以不能看到颜色就算带格式 —— 必须看颜色/字体是不是"非默认值"。
// 默认值特征：颜色是命名色(catalog，如 System textColor)；字体是 12pt 常规体。
let colorIsDefault: Bool = {
    guard let c = attrs[.foregroundColor] as? NSColor else { return true }
    return c.type == .catalog
}()
let fontIsDefault: Bool = {
    guard let f = attrs[.font] as? NSFont else { return true }
    return f.pointSize == 12 && !f.fontName.contains("Bold") && !f.fontName.contains("Italic")
}()

print("")
if !colorIsDefault || !fontIsDefault {
    print("结论：★ 带格式粘进来了（颜色非默认或字体非默认）")
} else {
    print("结论：✔ 纯文本粘贴（颜色与字体都是默认值）")
}
