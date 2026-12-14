import Foundation

enum Parse {
    private static let dateLocale = Locale(identifier: "zh_CN")

    private static let dfDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = dateLocale
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let dfTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = dateLocale
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let dfDateTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = dateLocale
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    private static let dfMonthDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = dateLocale
        f.dateFormat = "MM/dd"
        return f
    }()

    static func oneLine(_ s: String?) -> String {
        guard let s else { return "" }
        let replaced = s
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
        return regexReplace(replaced, pattern: " {2,}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripHtml(_ html: String?) -> String {
        guard var s = html, !s.isEmpty else { return "" }
        s = regexReplace(s, pattern: "(?is)<script[^>]*>.*?</script>", with: " ")
        s = regexReplace(s, pattern: "(?is)<style[^>]*>.*?</style>", with: " ")
        s = regexReplace(s, pattern: "(?is)<!--.*?-->", with: " ")
        s = regexReplace(s, pattern: "(?i)<br\\s*/?>", with: "\n")
        s = regexReplace(s, pattern: "(?i)</(p|div|li|tr|h[1-6]|section|article|blockquote)>", with: "\n")
        s = regexReplace(s, pattern: "(?i)</(td|th)>", with: "  ")
        s = regexReplace(s, pattern: "(?s)<[^>]+>", with: " ")
        s = decodeEntities(s)
        s = s.replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{3000}", with: " ")
        s = regexReplace(s, pattern: "[\\t\\u000B\\f\\r]+", with: " ")
        s = regexReplace(s, pattern: " *\\n *", with: "\n")
        s = regexReplace(s, pattern: "\\n{3,}", with: "\n\n")
        s = regexReplace(s, pattern: " {2,}", with: " ")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeEntities(_ s: String?) -> String {
        guard var t = s, !t.isEmpty else { return "" }
        let named: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
            ("&hellip;", "…"), ("&mdash;", "—"), ("&ldquo;", "“"), ("&rdquo;", "”")
        ]
        for (k, v) in named {
            t = t.replacingOccurrences(of: k, with: v)
        }
        guard let re = try? NSRegularExpression(pattern: "&#(x?[0-9a-fA-F]+);") else { return t }
        let ns = t as NSString
        let matches = re.matches(in: t, range: NSRange(location: 0, length: ns.length))
        if matches.isEmpty { return t }
        let out = NSMutableString(string: t)
        for m in matches.reversed() {
            let numStr = ns.substring(with: m.range(at: 1))
            let val: UInt32?
            if numStr.lowercased().hasPrefix("x") {
                val = UInt32(numStr.dropFirst(), radix: 16)
            } else {
                val = UInt32(numStr, radix: 10)
            }
            if let v = val, let scalar = UnicodeScalar(v) {
                out.replaceCharacters(in: m.range, with: String(scalar))
            }
        }
        return out as String
    }

    static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    static func fmtDate(_ ms: Int64) -> String {
        dfDate.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
    }

    static func fmtTime(_ ms: Int64) -> String {
        dfTime.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
    }

    static func fmtDateTime(_ ms: Int64) -> String {
        dfDateTime.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
    }

    static func fmtMonthDay(_ ms: Int64) -> String {
        dfMonthDay.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
    }

    static func countdown(_ deadlineMs: Int64) -> String {
        guard deadlineMs > 0 else { return "" }
        let left = deadlineMs - nowMs()
        if left <= 0 { return "已过期" }
        let days = left / (24 * 3600 * 1000)
        let hours = (left / (3600 * 1000)) % 24
        let mins = (left / (60 * 1000)) % 60
        if days > 0 {
            return hours > 0 ? "还剩 \(days) 天 \(hours) 小时" : "还剩 \(days) 天"
        }
        if hours > 0 {
            return "还剩 \(hours) 小时 \(mins) 分"
        }
        if mins > 0 {
            return "还剩 \(mins) 分钟"
        }
        return "不到 1 分钟"
    }

    static func splitLabels(_ text: String?) -> String {
        guard let text else { return "" }
        var s = text.replacingOccurrences(of: "\r", with: "\n")
        s = regexReplace(s, pattern: "(?=(?:课程名称|作业名称|开始时间|结束时间|截止时间|发布时间|作业内容)[:：])", with: "\n")
        s = regexReplace(s, pattern: "\\n{3,}", with: "\n\n")
        return s
    }

    static func buildDateMs(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int = 0) -> Int64? {
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = .current
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = second
        guard let date = comps.date else { return nil }
        let check = Calendar.current.dateComponents([.year, .month, .day], from: date)
        if check.year != year || check.month != month || check.day != day {
            return nil
        }
        return Int64(date.timeIntervalSince1970 * 1000)
    }

    private static let dateTimePattern =
        "(20\\d{2})\\s*[-/.年]\\s*(\\d{1,2})\\s*[-/.月]\\s*(\\d{1,2})\\s*日?\\s*(?:(\\d{1,2})\\s*[:：]\\s*(\\d{1,2})(?:\\s*[:：]\\s*(\\d{1,2}))?)?"
    private static let mdTimePattern =
        "(\\d{1,2})\\s*[-/.月]\\s*(\\d{1,2})\\s*日?\\s*(\\d{1,2})\\s*[:：]\\s*(\\d{1,2})(?:\\s*[:：]\\s*(\\d{1,2}))?"

    static func timeMillis(_ raw: String?) -> Int64? {
        guard let raw else { return nil }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        if regexMatchesExact(s, pattern: "^\\d{13}$"), let v = Int64(s), v > 1_000_000_000_000, v < 4_000_000_000_000 {
            return v
        }
        if regexMatchesExact(s, pattern: "^\\d{10}$"), let v = Int64(s) {
            let ms = v * 1000
            if ms > 1_000_000_000_000 && ms < 4_000_000_000_000 { return ms }
        }
        if let groups = firstGroups(s, pattern: dateTimePattern),
           let y = Int(groups[1]), let mo = Int(groups[2]), let d = Int(groups[3]) {
            let h = groups[4].isEmpty ? 0 : (Int(groups[4]) ?? 0)
            let mi = groups[5].isEmpty ? 0 : (Int(groups[5]) ?? 0)
            let sec = groups[6].isEmpty ? 0 : (Int(groups[6]) ?? 0)
            return buildDateMs(year: y, month: mo, day: d, hour: h, minute: mi, second: sec)
        }
        if let groups = firstGroups(s, pattern: mdTimePattern),
           let mo = Int(groups[1]), let d = Int(groups[2]),
           let h = Int(groups[3]), let mi = Int(groups[4]) {
            let sec = groups[5].isEmpty ? 0 : (Int(groups[5]) ?? 0)
            let year = Calendar.current.component(.year, from: Date())
            if let v = buildDateMs(year: year, month: mo, day: d, hour: h, minute: mi, second: sec) {
                if v < nowMs() - 60 * 86_400_000,
                   let nextYear = buildDateMs(year: year + 1, month: mo, day: d, hour: h, minute: mi, second: sec) {
                    return nextYear
                }
                return v
            }
        }
        if let e13 = first(s, "\\b(1\\d{12})\\b"), let v = Int64(e13), v > 1_000_000_000_000, v < 4_000_000_000_000 {
            return v
        }
        if let e10 = first(s, "\\b(1\\d{9})\\b"), let v = Int64(e10) {
            let ms = v * 1000
            if ms > 1_000_000_000_000 && ms < 4_000_000_000_000 { return ms }
        }
        return nil
    }

    static func first(_ src: String?, _ regex: String) -> String? {
        guard let src, let re = try? NSRegularExpression(pattern: regex) else { return nil }
        let ns = src as NSString
        guard let m = re.firstMatch(in: src, range: NSRange(location: 0, length: ns.length)) else { return nil }
        if m.numberOfRanges > 1, m.range(at: 1).location != NSNotFound {
            return ns.substring(with: m.range(at: 1))
        }
        return ns.substring(with: m.range)
    }

    static func firstGroups(_ src: String?, pattern: String) -> [String]? {
        guard let src, let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = src as NSString
        guard let m = re.firstMatch(in: src, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out: [String] = []
        for idx in 0..<m.numberOfRanges {
            let r = m.range(at: idx)
            out.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return out
    }

    static func allMatches(_ src: String?, pattern: String) -> [[String]] {
        guard let src, let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = src as NSString
        let ms = re.matches(in: src, range: NSRange(location: 0, length: ns.length))
        return ms.map { m in
            (0..<m.numberOfRanges).map { idx in
                let r = m.range(at: idx)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }

    static func regexReplace(_ src: String, pattern: String, with replacement: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return src }
        return re.stringByReplacingMatches(in: src, range: NSRange(location: 0, length: (src as NSString).length), withTemplate: replacement)
    }

    static func regexMatchesExact(_ src: String, pattern: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
        let len = (src as NSString).length
        return re.firstMatch(in: src, range: NSRange(location: 0, length: len)) != nil
    }

    static func containsAny(_ s: String?, _ keys: String...) -> Bool {
        guard let s else { return false }
        return keys.contains { s.contains($0) }
    }

    private static func dropChrome(_ html: String) -> String {
        var s = regexReplace(html, pattern: "(?is)<(nav|header|footer|aside|script|style|noscript|iframe|form)[^>]*>.*?</\\1\\s*>", with: " ")
        s = regexReplace(s, pattern: "(?is)<!--.*?-->", with: " ")
        return s
    }

    static func extractMainContent(_ html: String?) -> String {
        guard let html, !html.isEmpty else { return "" }
        let clean = dropChrome(html)
        let anchors = [
            "(?is)<div[^>]*(?:id|class)\\s*=\\s*[\"'][^\"']*(?:workContent|work-content|contentBox|content-box|markdown|article|richText|rich-text|questionContent|question-content)[^\"']*[\"'][^>]*>(.*?)</div>\\s*(?:</div>\\s*)*",
            "(?is)<(?:div|section|article)[^>]*(?:id|class)\\s*=\\s*[\"'][^\"']*content[^\"']*[\"'][^>]*>(.*?)</(?:div|section|article)>"
        ]
        for re in anchors {
            if let hit = first(clean, re) {
                let body = stripHtml(hit)
                if body.count >= 20 { return body }
            }
        }
        return stripHtml(clean)
    }

    private static let junkLines: Set<String> = [
        "提示", "知道了", "确定", "取消", "换一张", "暂时保存", "提交", "预览网页", "举报",
        "编辑", "删除", "作业", "作业作答", "名称", "版本", "描述", "简答题", "一.简答题",
        "保存", "关闭", "返回", "更多", "暂无", "暂无内容", "去完成", "查看详情"
    ]

    private static let junkContains: [String] = [
        "第三方库", "已安装", "Pandas", "pandas", "NumPy", "numpy", "SciPy", "scipy",
        "编译器版本", "编译配置", "C 语言编译", "C语言编译", "C 语言标准", "C语言标准",
        "GCC", "Clang", "DataFrame", "多维数组", "数值计算", "科学计算", "数据分析",
        "信号处理", "库，提供", "库,提供", "等数据结构", "数学函数", "统计、优化",
        "附件仅支持打开", "预览网页", "作答时间", "题量", "满分", "系统环境", "运行环境"
    ]

    static func looksLikeNoise(_ s: String?) -> Bool {
        guard let s else { return true }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count < 8 { return true }
        let markers = [
            "附件仅支持打开", "此附件", "环境提供", "原文未说明", "隐藏要求",
            "第三方库", "编译配置", "下载附件", "点击下载", "打开次数"
        ]
        return markers.contains { t.contains($0) }
    }

    static func cleanDetailText(_ detail: String?) -> String {
        guard let detail, !detail.isEmpty else { return "" }
        let raw = detail.components(separatedBy: CharacterSet.newlines)
        var kept: [String] = []
        var seen = Set<String>()
        for line in raw {
            let v = oneLine(line)
            if v.isEmpty || isJunkLine(v) || v.hasPrefix("此附件仅支持打开") || seen.contains(v) {
                continue
            }
            seen.insert(v)
            kept.append(v)
            if kept.count >= 40 { break }
        }
        var out = ""
        for v in kept {
            if !out.isEmpty && out.count + v.count + 1 > 1500 { break }
            if !out.isEmpty { out += "\n" }
            out += v
        }
        return out
    }

    private static func isJunkLine(_ v: String) -> Bool {
        if junkLines.contains(v) { return true }
        if junkContains.contains(where: { v.contains($0) }) { return true }
        if regexMatchesExact(v, pattern: "^\\d+(\\.\\d+)+$") || regexMatchesExact(v, pattern: "^[A-Z]{1,4}\\d{1,3}$") {
            return true
        }
        if regexMatchesExact(v, pattern: "^[一二三四五六七八九十]+\\s*[.．、].{0,20}$") &&
            (v.contains("简答") || v.contains("填空") || v.contains("选择")
             || v.contains("判断") || v.contains("计算") || v.contains("论述")) {
            return true
        }
        if regexMatchesExact(v, pattern: "^\\d{1,3}$") { return true }
        return !regexMatchesExact(v, pattern: ".*[\\p{L}\\p{N}].*")
    }
}
