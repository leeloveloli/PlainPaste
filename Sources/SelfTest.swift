import AppKit

// ============================================================================
// 自检：把"该拦的拦住、该放的放行"逐条在真实剪贴板上打一遍。
//
// 为什么要有它：这个工具最危险的地方不是"没净化"，而是"该放行的被误拦"
// —— 比如复制图片被剥成空、复制文件被毁、密码被写进日志。
// 这些光看代码看不出来，必须真跑。
//
// 跑法：PlainPaste --selftest
// 前置：必须先退出常驻实例，否则两个进程会互相改写剪贴板，结果不可信。
// 副作用：会改写系统剪贴板，结束时留一条说明文字。
// ============================================================================

func runSelfTest() -> Bool {
    let delegate = AppDelegate()
    var pass = 0
    var fail = 0

    func check(_ name: String, _ cond: Bool, _ detail: @autoclosure () -> String = "") {
        if cond {
            pass += 1
            print("  PASS  \(name)")
        } else {
            fail += 1
            print("  FAIL  \(name)   \(detail())")
        }
    }

    func timed(_ body: () -> Void) -> Double {
        let t0 = Date()
        body()
        return Date().timeIntervalSince(t0)
    }

    print("=== PlainPaste 自检 ===")

    // ======================= 第一组：该拦的要拦 =======================

    // 1. 标准场景：HTML + RTF + 纯文本 → 应被净化
    delegate.debugWrite(plain: "富文本样本",
                        html: "<p>富文本样本</p>",
                        rtf: #"{\rtf1\ansi 富文本样本}"#,
                        utf16: "富文本样本")
    delegate.debugSyncChangeCount()
    var acted = delegate.sink(reason: "selftest")
    check("富文本被净化", acted && !delegate.debugHasRich(),
          "acted=\(acted) stillRich=\(delegate.debugHasRich())")
    check("净化后文字完好无损", delegate.debugText() == "富文本样本",
          "got=\(delegate.debugText() ?? "nil")")
    check("净化后仍是纯文本剪贴板", delegate.debugHasType("public.utf8-plain-text"))
    check("UTF-16 纯文本变体被保留", delegate.debugHasType("public.utf16-plain-text"),
          "types=\((delegate.pb.types ?? []).map { $0.rawValue })")

    // 2. 幂等：已净化的内容再净化一次，应无动作
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("已净化内容不会被二次净化", acted == false, "acted=\(acted)")

    // 3. 只有 HTML、没有纯文本 → 应从 HTML 折出文字并净化
    delegate.debugClear()
    delegate.pb.setData("<p>折出来的文字</p>".data(using: .utf8)!, forType: .html)
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    let folded = (delegate.debugText() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    check("HTML-only 能折出纯文本", acted && folded == "折出来的文字",
          "acted=\(acted) got=[\(folded)]")

    // 4. ★一轮审查修复：只有 RTF、没有 HTML 也没有纯文本 → 也要能折出来
    delegate.debugClear()
    delegate.pb.setData(#"{\rtf1\ansi\deff0 {\fonttbl {\f0 Helvetica;}}\f0\fs32 RTFOnlySample}"#
                            .data(using: .utf8)!, forType: .rtf)
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    let rtfFolded = delegate.debugText() ?? ""
    check("RTF-only 能折出纯文本并净化", acted && rtfFolded.contains("RTFOnlySample") && !delegate.debugHasRich(),
          "acted=\(acted) got=[\(rtfFolded)]")

    // 5. ★一轮审查修复：解析失败要如实报告，不能谎称"没有文字"
    delegate.debugClear()
    delegate.pb.setData(Data([0x00, 0x01, 0x02, 0x03]), forType: .rtf)   // 垃圾数据
    delegate.debugSyncChangeCount()
    delegate.debugClearSkipReason()
    acted = delegate.sink(reason: "selftest")
    let reason = delegate.debugLastSkipReason()
    check("解析失败被如实识别（而非'没有文字'）",
          acted == false && reason.contains("解析"),
          "reason=[\(reason)]")

    // ======================= 第二组：该放的要放 =======================

    // 6. 纯文本原样放过
    delegate.debugWrite(plain: "纯文本样本")
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("纯文本不被动手", acted == false && delegate.debugText() == "纯文本样本", "acted=\(acted)")

    // 7. ★一轮审查修复：HTML 里含 <img> 的"图文混排"要保守放行，不能把图剥没
    delegate.debugWrite(plain: "图文样本", html: "<p>图文样本</p><img src=\"x.png\">")
    delegate.debugSyncChangeCount()
    delegate.debugClearSkipReason()
    acted = delegate.sink(reason: "selftest")
    check("HTML 含 <img> 时保守放行（不剥图）",
          acted == false && delegate.debugHasRich() && delegate.debugText() == "图文样本",
          "acted=\(acted) reason=[\(delegate.debugLastSkipReason())]")

    // 8. 文件剪贴板（即使带 HTML）也放过
    delegate.debugWrite(plain: "/tmp/x.txt", html: "<p>/tmp/x.txt</p>", fileURL: true)
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("文件剪贴板不被动手", acted == false && delegate.debugHasRich(), "acted=\(acted)")
    check("文件类型仍然在", delegate.debugHasType("public.file-url"))

    // 9. 隐私标记剪贴板放过
    delegate.debugWrite(plain: "password123", html: "<p>password123</p>", concealed: true)
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("隐私标记剪贴板不被动手", acted == false && delegate.debugHasRich(), "acted=\(acted)")
    check("隐私内容没被改写", delegate.debugText() == "password123")

    // 10. 纯图片（无文字）放过
    delegate.debugClear()
    delegate.pb.setData(Data([0xFF, 0xD8, 0xFF]), forType: NSPasteboard.PasteboardType("public.tiff"))
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("纯图片剪贴板不被动手",
          acted == false && delegate.debugHasType("public.tiff"), "acted=\(acted)")

    // 11. 空剪贴板不应崩
    delegate.debugClear()
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("空剪贴板安全", acted == false)

    // ======================= 第三组：安全网 =======================

    // 12. 撤销净化：还原被剥离的格式
    delegate.debugWrite(plain: "可撤销样本", html: "<p>可撤销样本</p>", rtf: #"{\rtf1\ansi 可撤销样本}"#)
    delegate.debugSyncChangeCount()
    _ = delegate.sink(reason: "selftest")
    check("净化后建立了快照", delegate.debugHasSnapshot())
    check("净化后确实没有格式了", delegate.debugHasRich() == false)
    let undone = delegate.undoLastSink()
    check("撤销后格式回来了", undone && delegate.debugHasRich() && delegate.debugText() == "可撤销样本",
          "undone=\(undone)")
    check("撤销后快照被清空（防重复撤销）", delegate.debugHasSnapshot() == false)

    // 13. ★二轮审查修复：写回失败时必须回滚，绝不能把剪贴板弄空
    delegate.debugWrite(plain: "回滚样本", html: "<p>回滚样本</p>")
    delegate.debugSyncChangeCount()
    delegate.debugForceWriteFailure = true            // 注入故障
    acted = delegate.sink(reason: "selftest")
    delegate.debugForceWriteFailure = false           // 立刻恢复，别影响后面用例
    check("写回失败时会回滚，剪贴板没被弄空",
          acted == false && delegate.debugHasRich() && delegate.debugText() == "回滚样本",
          "acted=\(acted) rich=\(delegate.debugHasRich()) text=\(delegate.debugText() ?? "nil")")

    // 14. ★二轮审查修复：格式数据超过快照上限时，宁可没有后悔药，
    //     也不能建一份残缺快照（撤销后会还原出半残剪贴板）
    delegate.debugClear()
    delegate.pb.setData(String(repeating: "x", count: 3_000_000).data(using: .utf8)!, forType: .rtf)
    delegate.pb.setString("大快照样本", forType: .string)
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("超过快照上限时不建残缺快照",
          acted && delegate.debugText() == "大快照样本" && delegate.debugHasSnapshot() == false,
          "acted=\(acted) hasSnapshot=\(delegate.debugHasSnapshot())")

    // 15. ★2026-12-14 优化：应用私有的"非格式类型"净化后必须保留 ——
    //     只剥格式数据（kRichTypes），其它类型一概不碰
    delegate.debugClear()
    delegate.pb.setString("私有类型样本", forType: .string)
    delegate.pb.setData("<p>私有类型样本</p>".data(using: .utf8)!, forType: .html)
    delegate.pb.setData(Data([9, 8, 7]), forType: NSPasteboard.PasteboardType("com.example.private"))
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("非格式的私有类型被保留",
          acted && delegate.debugHasType("com.example.private"),
          "acted=\(acted)")

    // 16. ★2026-12-14 优化：撤销不仅还原格式，UTF-16 等纯文本变体也要还原，
    //     还原后的剪贴板必须和净化前一致
    delegate.debugWrite(plain: "变体样本", html: "<p>变体样本</p>", utf16: "变体样本")
    delegate.debugSyncChangeCount()
    _ = delegate.sink(reason: "selftest")
    let undo2 = delegate.undoLastSink()
    check("撤销后 UTF-16 变体也还原",
          undo2 && delegate.debugHasType("public.utf16-plain-text"),
          "undone=\(undo2)")

    // ======================= 第四组：暂停状态机 =======================

    check("初始为激活", delegate.isActive == true)
    delegate.pauseAfter(60)
    check("暂停后不激活", delegate.isActive == false)
    delegate.pauseAfter(-1)                       // 置成"已过期"
    check("暂停到期后判定为激活", delegate.isActive == true)
    delegate.actionResume()

    delegate.pauseManual()
    check("手动暂停后不激活", delegate.isActive == false)
    delegate.actionResume()
    check("手动恢复后激活", delegate.isActive == true)

    // 15. 关键：暂停期间复制富文本，不能被净化（真实走 handleChange 入口）
    delegate.pauseManual()
    delegate.debugWrite(plain: "暂停中样本", html: "<p>暂停中样本</p>", rtf: #"{\rtf1\ansi 暂停中样本}"#)
    delegate.handleChange(expected: delegate.debugChangeCount())
    check("暂停期间 handleChange 不动手",
          delegate.debugHasRich() && delegate.debugText() == "暂停中样本",
          "stillRich=\(delegate.debugHasRich())")

    // 16. 恢复后同样的内容立刻被净化
    delegate.actionResume()
    delegate.handleChange(expected: delegate.debugChangeCount())
    check("恢复后 handleChange 立刻净化",
          delegate.debugHasRich() == false && delegate.debugText() == "暂停中样本",
          "stillRich=\(delegate.debugHasRich())")

    // ======================= 第五组：体量与性能 =======================

    // 17. 几 MB 的 HTML 不能把主线程卡住（扫 <img> 只扫开头一段）
    delegate.debugClear()
    let filler = String(repeating: "<p>正文填充</p>", count: 200_000)   // 约 3.8 MB
    delegate.pb.setData(("<html><body>" + filler + "</body></html>").data(using: .utf8)!, forType: .html)
    delegate.pb.setString("大文档样本", forType: .string)
    delegate.debugSyncChangeCount()
    var cost = 0.0
    acted = false
    cost = timed { acted = delegate.sink(reason: "selftest") }
    check("约 3.8MB 的 HTML 能快速处理（<1 秒）",
          acted && cost < 1.0, "耗时 \(String(format: "%.3f", cost)) 秒 acted=\(acted)")

    // 18. 大 HTML + 开头就有 <img> → 仍要保守放行
    delegate.debugClear()
    delegate.pb.setData(("<html><body><img src=\"a.png\">" + filler + "</body></html>").data(using: .utf8)!,
                        forType: .html)
    delegate.pb.setString("大图文样本", forType: .string)
    delegate.debugSyncChangeCount()
    cost = timed { acted = delegate.sink(reason: "selftest") }
    check("大 HTML 里的 <img> 也能识别并放行",
          acted == false && cost < 1.0, "耗时 \(String(format: "%.3f", cost)) 秒")

    // 19. ★二轮审查抓出的回归：<img> 出现在接近扫描边界处（约 195KB），
    //     且前面的中文恰好让截断点落在多字节字符中间 —— 不能因此漏检。
    delegate.debugClear()
    let prefix195k = String(repeating: "<p>正文填充</p>", count: 12_000)   // 约 228 KB（<256KB 窗口）
    let tail = String(repeating: "<p>尾部</p>", count: 20_000)
    delegate.pb.setData(("<html><body>" + prefix195k + "<img src=\"mid.png\">" + tail + "</body></html>")
                            .data(using: .utf8)!, forType: .html)
    delegate.pb.setString("中段有图样本", forType: .string)
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("扫描边界附近的 <img> 不会漏检（多字节截断也稳）",
          acted == false && delegate.debugHasRich(), "acted=\(acted)")

    // 20. 已知取舍（写死行为，避免以后误解）：
    //     <img> 出现在 256KB 扫描窗口之外时，识别不到 → 会照常净化。
    //     这是因为"为了识别一张藏在几 MB 文档末尾的图而每次全量解码"代价太高。
    delegate.debugClear()
    let longBody = String(repeating: "<p>正文填充</p>", count: 40_000)   // 约 520 KB
    delegate.pb.setData(("<html><body>" + longBody + "<img src=\"z.png\"></body></html>").data(using: .utf8)!,
                        forType: .html)
    delegate.pb.setString("末尾有图样本", forType: .string)
    delegate.debugSyncChangeCount()
    acted = delegate.sink(reason: "selftest")
    check("扫描窗口之外的图片按已知取舍处理（会净化）",
          acted && delegate.debugText() == "末尾有图样本", "acted=\(acted)")

    // ======================= 收尾 =======================

    delegate.debugClear()
    delegate.pb.setString("PlainPaste 自检完成", forType: .string)

    print("=== 自检结果：\(pass) 通过 / \(fail) 失败 ===")
    return true
}
