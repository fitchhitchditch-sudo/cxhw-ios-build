import Foundation

final class ChaoxingClient {
    private static let refInteraction =
        "https://mooc2-ans.chaoxing.com/mooc2-ans/visit/interaction?moocDomain=https://mooc1-1.chaoxing.com/mooc-ans"
    private static let courseListURL = "https://mooc2-ans.chaoxing.com/mooc2-ans/visit/courselistdata"
    private static let courseMiddleURL = "https://mooc1.chaoxing.com/visit/stucoursemiddle"
    private static let workListURL = "https://mooc1.chaoxing.com/mooc2/work/list"
    private static let gasTasksURL = "https://mooc1-api.chaoxing.com/gas/taskmsg"
    private static let noticeListURL = "https://notice.chaoxing.com/pc/notice/getNoticeList"

    private let cookie: String
    var gentle: Bool = true
    private(set) var source: String = ""
    private(set) var riskBlocked: Bool = false
    private(set) var riskNote: String = ""
    private(set) var fetchedCourseIds: Set<String> = []

    init(cookie: String) {
        self.cookie = ChaoxingHTTP.cleanCookie(cookie)
    }

    static func cookieValue(_ jar: String, name: String) -> String? {
        for part in jar.split(separator: ";") {
            let kv = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let eq = kv.firstIndex(of: "=") else { continue }
            let k = kv[..<eq].trimmingCharacters(in: .whitespacesAndNewlines)
            if k == name {
                return String(kv[kv.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    func puid() -> String {
        if let v = Self.cookieValue(cookie, name: "sso_puid"), !v.isEmpty { return v }
        if let v = Self.cookieValue(cookie, name: "_tid"), !v.isEmpty { return v }
        if let v = Self.cookieValue(cookie, name: "_uid"), !v.isEmpty { return v }
        return ""
    }

    private func pace() async {
        let baseMs: UInt64 = gentle ? 1100 : 450
        let jitterMs = UInt64.random(in: 0...(gentle ? 500 : 200))
        try? await Task.sleep(nanoseconds: (baseMs + jitterMs) * 1_000_000)
    }

    private func checkRisk(body: String) {
        guard !riskBlocked else { return }
        let head = body.count > 500 ? String(body.prefix(500)) : body
        let lower = head.lowercased()
        if lower.contains("antispider")
            || head.contains("操作异常")
            || head.contains("【9010】")
            || head.contains("请输入图片中的验证码")
            || (head.contains("9010") && head.contains("验证码")) {
            riskBlocked = true
            riskNote = "学习通要求图片验证码（风控 9010），先停手"
            LogStore.shared.w("risk blocked: \(riskNote)")
        }
    }

    private func checkRisk(resp: ChaoxingHTTP.Resp) {
        guard !riskBlocked else { return }
        if resp.url.lowercased().contains("antispider") {
            riskBlocked = true
            riskNote = "学习通把请求转到风控验证页（HTTP \(resp.code)），先停手"
            LogStore.shared.w("risk blocked: \(riskNote)")
            return
        }
        if resp.code == 202 {
            riskBlocked = true
            riskNote = "学习通返回 202（风控挑战），先停手"
            LogStore.shared.w("risk blocked: \(riskNote)")
            return
        }
        checkRisk(body: resp.body)
    }

    // MARK: - Fast Path (App API)

    func gasTasks() async -> [Assignment] {
        var out: [Assignment] = []
        let uid = puid()
        guard !uid.isEmpty else {
            LogStore.shared.w("gas: no puid in cookie")
            return out
        }
        var anyOk = false
        for page in 0..<4 {
            let offset = page * 50
            let url = "\(Self.gasTasksURL)?view=json&userid=\(urlEncode(uid))&type=&limit=50&offset=\(offset)&order=time&orderway=desc&fields=id,userid,taskrefid,classid,courseid,taskcreatetime,taskopentime,taskendtime,status,type,coursename,coursecover,title,dotaskurl,clientexam,finishstandard"
            let r = await ChaoxingHTTP.get(url, cookie: cookie, referer: "https://mooc1-api.chaoxing.com/")
            LogStore.shared.i("gas[\(offset)]: \(r.brief)")
            LogStore.shared.raw("gas_\(offset)", r.body)
            guard r.isOk, let data = r.body.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                break
            }
            let result = (obj["result"] as? Int) ?? Int("\(obj["result"] ?? 0)") ?? 0
            if result != 1 {
                LogStore.shared.w("gas: result=\(result)")
                break
            }
            guard let items = obj["data"] as? [[String: Any]], !items.isEmpty else { break }
            for it in items {
                var a = Assignment()
                a.name = (it["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                a.courseName = (it["coursename"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                a.courseId = stringVal(it["courseid"])
                a.classId = stringVal(it["classid"])
                a.workId = stringVal(it["taskrefid"])
                if a.workId.isEmpty { a.workId = stringVal(it["id"]) }
                a.cover = normalizeCoverURL(stringVal(it["coursecover"]))
                a.startMs = numVal(it["taskopentime"])
                a.deadlineMs = numVal(it["taskendtime"])
                let st = (it["status"] as? Int) ?? Int("\(it["status"] ?? 0)") ?? 0
                let typ = (it["type"] as? String) ?? "work"
                a.status = gasStatus(st, type: typ)
                var u = (it["dotaskurl"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !u.isEmpty && !u.hasPrefix("http") {
                    u = "https://mooc1.chaoxing.com" + (u.hasPrefix("/") ? "" : "/") + u
                }
                a.url = u
                if !a.name.isEmpty { out.append(a) }
            }
            anyOk = true
            if items.count < 50 { break }
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        if anyOk {
            source = "app"
            LogStore.shared.i("gas ok: \(out.count) tasks")
        }
        return out
    }

    private func stringVal(_ any: Any?) -> String {
        guard let any else { return "" }
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    private func numVal(_ any: Any?) -> Int64 {
        guard let any else { return 0 }
        if let n = any as? NSNumber { return normalizeEpoch(n.int64Value) }
        let s = "\(any)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return 0 }
        if let v = Int64(s) { return normalizeEpoch(v) }
        return Parse.timeMillis(s) ?? 0
    }

    private func normalizeEpoch(_ v: Int64) -> Int64 {
        if v > 100_000_000_000 { return v }
        if v > 1_000_000_000 { return v * 1000 }
        return 0
    }

    private func gasStatus(_ st: Int, type: String) -> String {
        let base: String
        switch st {
        case 0: base = "未交"
        case 1: base = "已交"
        case 2: base = "已批阅"
        case 3: base = "待批阅"
        case 4: base = "已过期"
        case 5: base = "已完成"
        case 6: base = "已批阅"
        default: base = "状态\(st)"
        }
        if !type.isEmpty && type != "work" {
            return (type == "exam" ? "考试·" : "\(type)·") + base
        }
        return base
    }

    // MARK: - Stable Web Path

    func courses() async -> [Course] {
        let form = "courseType=1&courseFolderId=0&query=&superstarClass=0"
        let r = await ChaoxingHTTP.postFormPc(
            "\(Self.courseListURL)?courseType=1&courseFolderId=0&superstarClass=0",
            cookie: cookie,
            referer: Self.refInteraction,
            form: form
        )
        LogStore.shared.i("courselist: \(r.brief)")
        LogStore.shared.raw("courselist", r.body)
        guard r.isOk else { return [] }
        checkRisk(resp: r)
        var parsed = Self.parseCourses(html: r.body)
        parsed = Self.dedupeCourses(parsed)
        LogStore.shared.i("courses: \(parsed.count)")
        return parsed
    }

    static func dedupeCourses(_ list: [Course]) -> [Course] {
        var map: [String: Course] = [:]
        var order: [String] = []
        for c in list {
            let k = "\(c.courseId)|\(c.classId)"
            if let existing = map[k] {
                var merged = existing
                if courseNameScore(c.name, seg: nil) > courseNameScore(existing.name, seg: nil) {
                    merged.name = c.name
                }
                if merged.cover.isEmpty && !c.cover.isEmpty { merged.cover = c.cover }
                if merged.cpi.isEmpty && !c.cpi.isEmpty { merged.cpi = c.cpi }
                map[k] = merged
            } else {
                map[k] = c
                order.append(k)
            }
        }
        return order.compactMap { map[$0] }
    }

    static func parseCourses(html: String) -> [Course] {
        var out: [Course] = []
        guard !html.isEmpty else { return out }
        guard let re = try? NSRegularExpression(pattern: "(?is)<a\\b[^>]*?href\\s*=\\s*[\"']([^\"']*stucoursemiddle[^\"']*)[\"'][^>]*>") else {
            return out
        }
        let ns = html as NSString
        let ms = re.matches(in: html, range: NSRange(location: 0, length: ns.length))
        for i in 0..<ms.count {
            let m = ms[i]
            let href = Parse.decodeEntities(ns.substring(with: m.range(at: 1)))
            let from = m.range.location + m.range.length
            let to = i + 1 < ms.count ? ms[i + 1].range.location : min(ns.length, from + 4000)
            let seg = to > from ? ns.substring(with: NSRange(location: from, length: to - from)) : ""

            var c = Course()
            c.courseId = queryOf(href, key: "courseid")
            c.classId = queryOf(href, key: "clazzid")
            c.cpi = queryOf(href, key: "cpi")
            c.name = nameFromSegment(seg)
            if c.name.isEmpty {
                let back = max(0, m.range.location - 800)
                c.name = nameFromSegment(ns.substring(with: NSRange(location: back, length: m.range.location - back)))
            }
            c.cover = coverFromSegment(seg)
            if c.cover.isEmpty {
                let back2 = max(0, m.range.location - 1200)
                let end2 = min(ns.length, from + 800)
                c.cover = coverFromSegment(ns.substring(with: NSRange(location: back2, length: end2 - back2)))
            }
            if !c.courseId.isEmpty { out.append(c) }
        }
        return out
    }

    static func coverFromSegment(_ seg: String) -> String {
        guard !seg.isEmpty else { return "" }
        let patterns = [
            "(?is)<img[^>]*?class\\s*=\\s*[\"'][^\"']*(course-cover|cover|portrait)[^\"']*[\"'][^>]*?src\\s*=\\s*[\"']([^\"']+)[\"']",
            "(?is)<img[^>]*?data-original\\s*=\\s*[\"']([^\"']+)[\"']",
            "(?is)<img[^>]*?src\\s*=\\s*[\"']([^\"']+)[\"']",
            "(?is)background-image\\s*:\\s*url\\(\\s*[\"']?([^\"')]+)[\"']?\\s*\\)"
        ]
        for (idx, p) in patterns.enumerated() {
            if let g = Parse.firstGroups(seg, pattern: p) {
                let raw = Parse.decodeEntities(idx == 0 ? g[2] : g[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                let norm = normalizeCoverURL(raw)
                if !norm.isEmpty { return norm }
            }
        }
        return ""
    }

    private static func normalizeCoverURL(_ raw: String) -> String {
        var u = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard u.count >= 8 else { return "" }
        if u.hasPrefix("//") { u = "https:" + u }
        else if u.hasPrefix("/") { u = "https://mooc2-ans.chaoxing.com" + u }
        guard u.hasPrefix("http") else { return "" }
        if u.hasPrefix("http://") { u = "https://" + u.dropFirst(7) }
        let low = u.lowercased()
        if low.contains("logo") || low.contains("default") || low.contains("icon") { return "" }
        return u
    }

    static func nameFromSegment(_ seg: String) -> String {
        guard !seg.isEmpty else { return "" }
        var cands: [(String, Int)] = []
        let named = [
            "(?is)class\\s*=\\s*[\"'][^\"']*course-name[^\"']*[\"'][^>]*?title\\s*=\\s*[\"']([^\"']{1,60})[\"']",
            "(?is)title\\s*=\\s*[\"']([^\"']{1,60})[\"'][^>]*?class\\s*=\\s*[\"'][^\"']*course-name[^\"']*[\"']"
        ]
        for p in named {
            for g in Parse.allMatches(seg, pattern: p) where g.count > 1 {
                cands.append((g[1], 4))
            }
        }
        for g in Parse.allMatches(seg, pattern: "(?is)class\\s*=\\s*[\"'][^\"']*course-name[^\"']*[\"'][^>]*>(.*?)</") where g.count > 1 {
            cands.append((Parse.stripHtml(g[1]), 4))
        }
        for g in Parse.allMatches(seg, pattern: "(?is)<h[34][^>]*>(.*?)</h[34]>") where g.count > 1 {
            cands.append((Parse.stripHtml(g[1]), 1))
        }
        for g in Parse.allMatches(seg, pattern: "(?is)title\\s*=\\s*[\"']([^\"']{2,60})[\"']") where g.count > 1 {
            cands.append((g[1], 0))
        }
        var best = ""
        var bestScore = Int.min
        for (raw, bonus) in cands {
            let v = cleanCourseName(raw)
            guard !v.isEmpty else { continue }
            let s = courseNameScore(v, seg: seg) + bonus
            if s > bestScore {
                bestScore = s
                best = v
            }
        }
        return best
    }

    private static let subjectRegex =
        ".*(数学|物理|化学|英语|工程|实验|历史|思政|体育|计算|导论|概论|原理|分析|技术|基础|写作|听说|语文|政治|经济|管理|设计|美术|音乐|代数|概率|统计|函数|力学|方程|几何|光学|热学|电磁|电路|程序|算法|数据|网络|编译|汇编|微积分|线性|信号|通信|材料|生物|天文|测绘|制图|药学|医学|法学|哲学|文学|新闻|教育|心理|社会|金融|会计|营销|物流|环境|能源|结构|水利|机械|自动化|控制|电子|电气|信息|软件|系统|安全|离散|数值|运筹|拓扑|微分|积分|向量|矩阵|行列式|复数|极限|级数|建模|Python|C语言|Java|数据库|英语听说|读写|军训|形势与政策).*"

    private static let junkNameWords: [String] = [
        "通知", "公告", "提示", "升级", "欢迎", "登录", "注册", "消息", "客服", "帮助",
        "承诺书", "诚信", "在线学习", "须知", "指南", "手册", "说明", "介绍", "问卷", "调查",
        "海报", "横幅", "活动", "比赛", "报名", "下载", "更新", "版本", "隐私", "协议",
        "迎新", "开学", "导学", "操作", "常见问题", "反馈", "评价", "评分", "学习通", "超星"
    ]

    static func isJunkName(_ s: String?) -> Bool {
        let v = Parse.oneLine(s).trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty { return true }
        return junkNameWords.contains { v.contains($0) }
    }

    static func looksLikeCourse(_ s: String?) -> Bool {
        let v = Parse.oneLine(s).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty, !isJunkName(v) else { return false }
        if Parse.regexMatchesExact(v, pattern: ".*[（(][^)）]{1,14}[)）].*") { return true }
        return Parse.regexMatchesExact(v, pattern: subjectRegex)
    }

    static func cleanCourseName(_ raw: String?) -> String {
        var v = Parse.oneLine(raw)
        v = Parse.regexReplace(v, pattern: "^[\"'“”‘’\\s]+|[\"'“”‘’\\s]+$", with: "")
        guard !v.isEmpty else { return "" }
        if Parse.regexMatchesExact(v, pattern: "^(课程|章节|班级)?\\s*\\d{3,}$") { return "" }
        if Parse.regexMatchesExact(v, pattern: "^\\d{3,}$") { return "" }
        if v.count <= 1 && !Parse.regexMatchesExact(v, pattern: "^[\\u4e00-\\u9fa5]$") { return "" }
        if ["进入课程", "课程详情", "查看更多", "学习通"].contains(v) { return "" }
        if isJunkName(v) { return "" }
        return v
    }

    static func courseNameScore(_ name: String?, seg: String?) -> Int {
        guard let name else { return -100 }
        let v = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return -100 }
        var s = 4
        if Parse.regexMatchesExact(v, pattern: ".*[（(][^)）]{1,12}[)）].*") { s += 6 }
        if v.count >= 5 { s += 5 }
        if v.count >= 8 { s += 2 }
        let subject = Parse.regexMatchesExact(v, pattern: subjectRegex)
        if subject {
            s += 5
        } else if Parse.regexMatchesExact(v, pattern: "^[\\u4e00-\\u9fa5]{5,}$") {
            s += 2
        }
        if Parse.regexMatchesExact(v, pattern: "^[\\u4e00-\\u9fa5]{2,4}$") && !subject {
            let marked = seg.map { $0.contains("教师") || $0.contains("老师") || $0.contains("讲师") } ?? false
            s += marked ? -8 : -1
        }
        if let seg, let range = seg.range(of: v) {
            let dist = seg.distance(from: seg.startIndex, to: range.lowerBound)
            let startIdx = seg.index(seg.startIndex, offsetBy: max(0, dist - 12))
            let prefix = String(seg[startIdx..<range.lowerBound])
            if prefix.contains("教师") || prefix.contains("老师") || prefix.contains("讲师") {
                s -= 5
            }
        }
        return s
    }

    static func queryOf(_ url: String, key: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: key)
        return Parse.first(url, "[?&]\(escaped)=([^&#]*)") ?? ""
    }

    func middle(_ c: inout Course) async -> Bool {
        let url = "\(Self.courseMiddleURL)?courseid=\(c.courseId)&clazzid=\(c.classId)&cpi=\(c.cpi)&ismooc2=1&v=2"
        let r = await ChaoxingHTTP.getPc(url, cookie: cookie, referer: Self.refInteraction)
        LogStore.shared.i("middle[\(c.name)]: \(r.brief)")
        guard r.isOk else { return false }
        checkRisk(resp: r)
        c.enc = Self.inputValue(r.body, id: "enc")
        c.workEnc = Self.inputValue(r.body, id: "workEnc")
        c.openc = Self.inputValue(r.body, id: "openc")
        if c.workEnc.isEmpty { c.workEnc = Self.jsVar(r.body, name: "workEnc") }
        if c.enc.isEmpty { c.enc = Self.jsVar(r.body, name: "enc") }
        if c.openc.isEmpty { c.openc = Self.jsVar(r.body, name: "openc") }
        let nm = Self.nameFromHtml(r.body)
        let better = Self.betterCourse(c.name, nm)
        if better != c.name {
            LogStore.shared.i("course name from middle page: \(c.name) -> \(better)")
            c.name = better
        }
        return !c.workEnc.isEmpty
    }

    static func betterCourse(_ a: String?, _ b: String?) -> String {
        let x = Parse.oneLine(a)
        let y = Parse.oneLine(b)
        let xj = isJunkName(x)
        let yj = isJunkName(y)
        if y.isEmpty || yj { return xj ? "" : x }
        if x.isEmpty || xj { return y }
        let yc = looksLikeCourse(y)
        let xc = looksLikeCourse(x)
        if yc != xc { return yc ? y : x }
        return courseNameScore(y, seg: nil) > courseNameScore(x, seg: nil) ? y : x
    }

    static func nameFromHtml(_ html: String?) -> String {
        guard let html, !html.isEmpty else { return "" }
        var cands: [String] = []
        for g in Parse.allMatches(html, pattern: "(?is)class\\s*=\\s*[\"'][^\"']*(?:crumb|breadcrumb|position|path)[^\"']*[\"'][^>]*>(.*?)</(?:div|ul|p|section|nav)>") where g.count > 1 {
            let t = Parse.oneLine(Parse.stripHtml(g[1]))
            guard !t.isEmpty else { continue }
            for seg in t.components(separatedBy: CharacterSet(charactersIn: ">》＜＞｜|›»→")) {
                let v = cleanCourseName(seg)
                if !v.isEmpty { cands.append(v) }
            }
        }
        for g in Parse.allMatches(html, pattern: "(?is)<h[123][^>]*>(.*?)</h[123]>") where g.count > 1 {
            let v = cleanCourseName(Parse.stripHtml(g[1]))
            if !v.isEmpty && v.count <= 40 { cands.append(v) }
        }
        for g in Parse.allMatches(html, pattern: "(?is)<title[^>]*>(.*?)</title>") where g.count > 1 {
            for seg in Parse.stripHtml(g[1]).components(separatedBy: CharacterSet(charactersIn: ">》＜＞｜|›»→-—–")) {
                let v = cleanCourseName(seg)
                if !v.isEmpty && v.count <= 40 { cands.append(v) }
            }
        }
        var best = ""
        var bestScore = Int.min
        for v in cands {
            var s = courseNameScore(v, seg: nil)
            if looksLikeCourse(v) { s += 40 }
            if s > bestScore {
                bestScore = s
                best = v
            }
        }
        return best
    }

    private static func jsVar(_ body: String, name: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        return Parse.first(body, "(?i)(?:var|let|const)\\s+\(escaped)\\s*=\\s*['\"]([^'\"]+)['\"]") ?? ""
    }

    static func inputValue(_ html: String, id: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: id)
        let wantPat = "(?is)\\bid\\s*=\\s*[\"']\(escaped)[\"']"
        for g in Parse.allMatches(html, pattern: "(?is)<input[^>]*>") {
            let tag = g[0]
            guard Parse.regexMatchesExact(tag, pattern: wantPat) else { continue }
            if let v = Parse.first(tag, "(?i)value\\s*=\\s*\"([^\"]*)\"") {
                return Parse.decodeEntities(v)
            }
            if let v2 = Parse.first(tag, "(?i)value\\s*=\\s*'([^']*)'") {
                return Parse.decodeEntities(v2)
            }
        }
        return ""
    }

    func works(_ c: Course) async -> [Assignment] {
        var out: [Assignment] = []
        let url = "\(Self.workListURL)?courseId=\(c.courseId)&classId=\(c.classId)&cpi=\(c.cpi)&ut=s&openc=\(urlEncode(c.openc))&enc=\(urlEncode(c.workEnc))&t=\(Parse.nowMs())&stuenc=\(urlEncode(c.enc))&isdisplaytable=2"
        let referer = "\(Self.courseMiddleURL)?courseid=\(c.courseId)&clazzid=\(c.classId)&cpi=\(c.cpi)&ismooc2=1&v=2"
        let r = await ChaoxingHTTP.getPc(url, cookie: cookie, referer: referer)
        LogStore.shared.i("worklist[\(c.name)]: \(r.brief)")
        guard r.isOk else { return out }
        if r.body.contains("没有此页面访问权限") {
            LogStore.shared.w("worklist \(c.name): enc 无效")
            return out
        }
        checkRisk(resp: r)
        if !riskBlocked && !c.courseId.isEmpty {
            fetchedCourseIds.insert(c.courseId)
        }

        for g in Parse.allMatches(r.body, pattern: "(?is)<li[^>]*data=\"([^\"]+)\"[^>]*>(.*?)</li>") where g.count > 2 {
            let dataRaw = Parse.decodeEntities(g[1])
            let dataUrl = dataRaw.removingPercentEncoding ?? dataRaw
            let inner = g[2]
            var a = Assignment()
            a.courseId = c.courseId
            a.classId = c.classId
            a.personId = c.personId
            a.courseName = c.name
            a.cover = c.cover
            var name = firstP(inner, cls: "overHidden2")
            if name.isEmpty { name = firstP(inner, cls: "overHidden") }
            if name.isEmpty { name = Parse.stripHtml(inner) }
            a.name = Parse.oneLine(name)
            a.status = Parse.oneLine(firstP(inner, cls: "status"))
            a.url = dataUrl.hasPrefix("http") ? dataUrl : "https://mooc1.chaoxing.com" + (dataUrl.hasPrefix("/") ? "" : "/") + dataUrl
            a.workId = Self.queryOf(a.url, key: "workId")
            if a.workId.isEmpty { a.workId = Self.queryOf(dataUrl, key: "workId") }
            guard !a.name.isEmpty else { continue }
            out.append(a)
        }
        return out
    }

    private func firstP(_ html: String, cls: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: cls)
        if let v = Parse.first(html, "(?is)<p[^>]*class=\"[^\"]*\(escaped)[^\"]*\"[^>]*>(.*?)</p>") {
            return Parse.stripHtml(v)
        }
        if let v2 = Parse.first(html, "(?is)<[^>]*class=\"[^\"]*\(escaped)[^\"]*\"[^>]*>(.*?)</[^>]+>") {
            return Parse.stripHtml(v2)
        }
        return ""
    }

    func detail(_ a: inout Assignment) async -> Bool {
        guard !a.url.isEmpty else { return false }
        let url = a.url.hasPrefix("http") ? a.url : "https://mooc1.chaoxing.com" + (a.url.hasPrefix("/") ? "" : "/") + a.url
        let r = await ChaoxingHTTP.getPc(url, cookie: cookie, referer: "https://mooc1.chaoxing.com/")
        LogStore.shared.i("detail[\(a.titlePart)]: \(r.brief)")
        guard r.isOk else { return false }
        checkRisk(resp: r)
        let text = Parse.stripHtml(r.body)
        if text.contains("没有此页面访问权限") || text.contains("请先登录") { return false }
        Self.parseTimes(text, into: &a)
        a.courseName = Self.betterCourse(a.courseName, Self.nameFromHtml(r.body))
        var meta = ""
        if let q = Parse.first(text, "题量[:：]\\s*(\\d+)") { meta += "题量 \(q) " }
        if let f = Parse.first(text, "满分[:：]\\s*(\\d+(?:\\.\\d+)?)") { meta += "满分 \(f)" }
        var body = Parse.extractMainContent(r.body)
        if body.count < 80 { body = text }
        body = Parse.cleanDetailText(body)
        if body.count > 3000 { body = String(body.prefix(3000)) }
        if body.trimmingCharacters(in: .whitespacesAndNewlines).count < 12 { body = "" }
        let mTrim = meta.trimmingCharacters(in: .whitespacesAndNewlines)
        a.detail = (mTrim.isEmpty ? "" : "\(mTrim)\n") + body
        return true
    }

    @discardableResult
    static func parseTimes(_ text: String, into a: inout Assignment) -> Bool {
        guard !text.isEmpty else { return false }
        if let y = Parse.firstGroups(
            text,
            pattern: "作答时间[:：]\\s*(\\d{4})\\s*[-/]\\s*(\\d{1,2})\\s*[-/]\\s*(\\d{1,2})\\s+(\\d{1,2})[:：](\\d{1,2})\\s*至\\s*(\\d{4})\\s*[-/]\\s*(\\d{1,2})\\s*[-/]\\s*(\\d{1,2})\\s+(\\d{1,2})[:：](\\d{1,2})"
        ), y.count >= 11,
           let y1 = Int(y[1]), let m1 = Int(y[2]), let d1 = Int(y[3]), let h1 = Int(y[4]), let mi1 = Int(y[5]),
           let y2 = Int(y[6]), let m2 = Int(y[7]), let d2 = Int(y[8]), let h2 = Int(y[9]), let mi2 = Int(y[10]) {
            a.startMs = Parse.buildDateMs(year: y1, month: m1, day: d1, hour: h1, minute: mi1) ?? 0
            a.deadlineMs = Parse.buildDateMs(year: y2, month: m2, day: d2, hour: h2, minute: mi2) ?? 0
            return true
        }
        if let m = Parse.firstGroups(
            text,
            pattern: "作答时间[:：]\\s*(\\d{1,2})\\s*-\\s*(\\d{1,2})\\s+(\\d{1,2})[:：](\\d{1,2})\\s*至\\s*(\\d{1,2})\\s*-\\s*(\\d{1,2})\\s+(\\d{1,2})[:：](\\d{1,2})"
        ), m.count >= 9,
           let mo1 = Int(m[1]), let d1 = Int(m[2]), let h1 = Int(m[3]), let mi1 = Int(m[4]),
           let mo2 = Int(m[5]), let d2 = Int(m[6]), let h2 = Int(m[7]), let mi2 = Int(m[8]) {
            a.startMs = guessYear(month: mo1, day: d1, hour: h1, minute: mi1)
            a.deadlineMs = guessYear(month: mo2, day: d2, hour: h2, minute: mi2)
            return true
        }
        var got = false
        if let st = findStart(text), st > 0 {
            a.startMs = st
            got = true
        }
        if let dl = findDeadline(text), dl > 0 {
            a.deadlineMs = dl
            got = true
        }
        return got
    }

    private static func findStart(_ text: String) -> Int64? {
        if let y = Parse.firstGroups(text, pattern: "(?:开始时间|起始时间|发布时间|开始)[:：]?\\s*(\\d{4})\\s*[-/]\\s*(\\d{1,2})\\s*[-/]\\s*(\\d{1,2})\\s+(\\d{1,2})[:：](\\d{1,2})"),
           y.count >= 6, let yr = Int(y[1]), let mo = Int(y[2]), let d = Int(y[3]), let h = Int(y[4]), let mi = Int(y[5]) {
            return Parse.buildDateMs(year: yr, month: mo, day: d, hour: h, minute: mi)
        }
        if let m = Parse.first(text, "(?:开始时间|起始时间|发布时间|开始)[:：]?\\s*([0-9]{1,2}[-/月][0-9]{1,2}[日]?\\s*[0-9]{1,2}[:：][0-9]{1,2})") {
            return Parse.timeMillis(m)
        }
        return nil
    }

    private static func findDeadline(_ text: String) -> Int64? {
        if let y = Parse.firstGroups(text, pattern: "(?:截止时间|结束时间|deadline)[:：]?\\s*(\\d{4})\\s*[-/]\\s*(\\d{1,2})\\s*[-/]\\s*(\\d{1,2})\\s+(\\d{1,2})[:：](\\d{1,2})"),
           y.count >= 6, let yr = Int(y[1]), let mo = Int(y[2]), let d = Int(y[3]), let h = Int(y[4]), let mi = Int(y[5]) {
            return Parse.buildDateMs(year: yr, month: mo, day: d, hour: h, minute: mi)
        }
        if let m = Parse.first(text, "(?:截止时间|结束时间|截止|deadline)[:：]?\\s*([0-9]{1,2}[-/月][0-9]{1,2}[日]?\\s*[0-9]{1,2}[:：][0-9]{1,2})") {
            return Parse.timeMillis(m)
        }
        return nil
    }

    private static func guessYear(month: Int, day: Int, hour: Int, minute: Int) -> Int64 {
        let year = Calendar.current.component(.year, from: Date())
        let t = Parse.buildDateMs(year: year, month: month, day: day, hour: hour, minute: minute) ?? 0
        if t < Parse.nowMs() - 180 * 86_400_000 {
            return Parse.buildDateMs(year: year + 1, month: month, day: day, hour: hour, minute: minute) ?? t
        }
        return t
    }

    // MARK: - Notice Fallback

    func noticeWorks() async -> [Assignment] {
        let form = "type=0&notice_type=0&lastValue=&sort=0&folderUUID=&kw=&pageSize=20"
        let r = await ChaoxingHTTP.postFormPc(
            Self.noticeListURL,
            cookie: cookie,
            referer: "https://notice.chaoxing.com/pc/notice/myNotice",
            form: form
        )
        LogStore.shared.i("notice: \(r.brief)")
        guard r.isOk else { return [] }
        checkRisk(resp: r)
        guard let data = r.body.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let notices = obj["notices"] as? [String: Any],
              let list = notices["list"] as? [[String: Any]] else {
            return []
        }
        var out: [Assignment] = []
        for it in list {
            if var a = Self.parseNotice(title: it["title"] as? String ?? "", contentHtml: it["content"] as? String ?? "") {
                a.workId = it["uuid"] as? String ?? ""
                out.append(a)
            }
        }
        return out
    }

    static func parseNotice(title: String, contentHtml: String) -> Assignment? {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = "\(t)\n\(Parse.stripHtml(contentHtml))"
        guard Parse.containsAny(text, "作业", "截止", "结束时间") else { return nil }
        var a = Assignment()
        let labeled = Parse.splitLabels(text)
        a.courseName = cutAtLabel(Parse.first(labeled, "(?m)^[ \\t]*课程名称[:：][ \\t]*([^\\n]{1,40})") ?? "")
        a.name = cutAtLabel(Parse.first(labeled, "(?m)^[ \\t]*作业名称[:：][ \\t]*([^\\n]{1,60})") ?? "")
        if a.name.isEmpty { a.name = titleFromNotice(t) }
        if a.courseName.isEmpty { a.courseName = (Parse.first(t, "《([^》]{1,40})》") ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        if courseNameScore(a.courseName, seg: text) < 0 {
            let fromTitle = (Parse.first(t, "《([^》]{1,40})》") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !fromTitle.isEmpty && courseNameScore(fromTitle, seg: text) > courseNameScore(a.courseName, seg: text) {
                a.courseName = fromTitle
            }
        }
        if courseNameScore(a.courseName, seg: text) < 0 { a.courseName = "" }
        parseTimes(labeled, into: &a)
        guard a.deadlineMs > 0, !a.name.isEmpty else { return nil }
        a.status = "通知"
        a.detail = text.count > 3000 ? String(text.prefix(3000)) : text
        return a
    }

    private static func titleFromNotice(_ title: String) -> String {
        let s = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let after = Parse.first(s, "》\\s*([^》\\n]{1,60})$"), !after.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return after.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    private static func cutAtLabel(_ s: String) -> String {
        var v = s.trimmingCharacters(in: .whitespacesAndNewlines)
        for k in ["课程名称", "作业名称", "开始时间", "结束时间", "截止时间", "发布时间"] {
            if let r = v.range(of: k), r.lowerBound > v.startIndex {
                v = String(v[..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return v
    }

    private func mergeNotices(into out: inout [Assignment]) async {
        guard !riskBlocked else { return }
        let ns = await noticeWorks()
        for a in ns {
            if let idx = out.firstIndex(where: { Self.sameAssignment(a, $0) }) {
                if Self.courseNameScore(a.courseName, seg: nil) > Self.courseNameScore(out[idx].courseName, seg: nil) {
                    out[idx].courseName = a.courseName
                }
            } else {
                out.append(a)
            }
        }
    }

    static func sameAssignment(_ a: Assignment, _ b: Assignment) -> Bool {
        let na = a.status == "通知"
        let nb = b.status == "通知"
        let wa = a.workId.trimmingCharacters(in: .whitespacesAndNewlines)
        let wb = b.workId.trimmingCharacters(in: .whitespacesAndNewlines)
        if na == nb && !wa.isEmpty && !wb.isEmpty { return wa == wb }

        let ca = Parse.oneLine(a.courseName)
        let cb = Parse.oneLine(b.courseName)
        let ba = bare(a.name)
        let bb = bare(b.name)
        let sameName = !ba.isEmpty && (ba == bb || (ba.count >= 3 && bb.count >= 3 && (ba.contains(bb) || bb.contains(ba))))
        let sameCourse = ca.isEmpty || cb.isEmpty || ca == cb
        let lousy = courseNameScore(ca, seg: nil) < 0 || courseNameScore(cb, seg: nil) < 0
        if na != nb {
            if a.deadlineMs > 0 && b.deadlineMs > 0 && abs(a.deadlineMs - b.deadlineMs) <= 120_000 {
                return sameName || sameCourse || lousy
            }
            return (sameCourse || lousy) && sameName
        }
        if a.deadlineMs <= 0 || b.deadlineMs <= 0 {
            return a.deadlineMs == b.deadlineMs && Parse.oneLine(a.name) == Parse.oneLine(b.name)
        }
        let gap = abs(a.deadlineMs - b.deadlineMs)
        guard gap == 0 else { return false }
        if !ca.isEmpty && !cb.isEmpty && ca != cb { return false }
        return Parse.oneLine(a.name) == Parse.oneLine(b.name)
    }

    static func bare(_ s: String) -> String {
        Parse.regexReplace(Parse.oneLine(s), pattern: "\\s+", with: "")
    }

    static func dedupeAssignments(_ list: inout [Assignment]) {
        guard list.count >= 2 else { return }
        var keep: [Assignment] = []
        for a in list {
            if let at = keep.firstIndex(where: { sameAssignment(a, $0) }) {
                let cur = keep[at]
                let aNotice = a.status == "通知"
                let curNotice = cur.status == "通知"
                let better: Bool
                if curNotice && !aNotice {
                    better = true
                } else if !curNotice && aNotice {
                    better = false
                } else {
                    better = infoScore(a) > infoScore(cur)
                }
                var win = better ? a : cur
                let lose = better ? cur : a
                if courseNameScore(lose.courseName, seg: nil) > courseNameScore(win.courseName, seg: nil) {
                    win.courseName = lose.courseName
                }
                if win.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { win.name = lose.name }
                if win.cover.isEmpty { win.cover = lose.cover }
                keep[at] = win
            } else {
                keep.append(a)
            }
        }
        list = keep
    }

    private static func infoScore(_ a: Assignment) -> Int {
        var s = 0
        if !a.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { s += 2 }
        if !a.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { s += 2 }
        if !a.courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { s += 1 }
        if a.startMs > 0 { s += 1 }
        return s
    }

    // MARK: - Profile & Orchestration

    private func warmup() async {
        guard !cookie.isEmpty else { return }
        let r = await ChaoxingHTTP.getPc("https://mooc1.chaoxing.com/mooc-ans/", cookie: cookie, referer: "https://i.chaoxing.com/")
        LogStore.shared.i("warmup: \(r.brief)")
        await pace()
    }

    func whoAmI(prefs: inout AppPreferences) async {
        await pace()
        let r = await ChaoxingHTTP.getPc("https://i.chaoxing.com/base", cookie: cookie, referer: "https://i.chaoxing.com/")
        guard r.isOk else { return }
        let pats = [
            "(?is)<span[^>]*class\\s*=\\s*[\"'][^\"']*(?:user-?name|userName|nick-?name|nickname)[^\"']*[\"'][^>]*>([^<]{1,30})<",
            "(?is)<p[^>]*class\\s*=\\s*[\"'][^\"']*(?:user-?name|nickname)[^\"']*[\"'][^>]*>([^<]{1,30})<",
            "(?is)<(?:h3|h4)[^>]*class\\s*=\\s*[\"'][^\"']*name[^\"']*[\"'][^>]*>([^<]{1,30})<"
        ]
        for p in pats {
            if let v = Parse.first(r.body, p) {
                let name = Parse.stripHtml(v).trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty && name.count <= 30 {
                    prefs.userName = name
                    break
                }
            }
        }
        var avatar = Parse.first(r.body, "(?i)(?:src|data-src)\\s*=\\s*[\"'](https?://photo\\.chaoxing\\.com[^\"']*)[\"']") ?? ""
        if avatar.isEmpty {
            avatar = Parse.first(r.body, "(?i)(?:src|data-src)\\s*=\\s*[\"'](https?://[^\"']*chaoxing[^\"']*(?:avatar|portrait|photo)[^\"']*)[\"']") ?? ""
        }
        avatar = avatar.trimmingCharacters(in: .whitespacesAndNewlines)
        if avatar.hasPrefix("http://") { avatar = "https://" + avatar.dropFirst(7) }
        if !avatar.isEmpty { prefs.userAvatar = avatar }
    }

    func fetchAll(prefs: inout AppPreferences, onProgress: @escaping @Sendable (String, Int) async -> Void) async -> [Assignment] {
        var out: [Assignment] = []
        var cs: [Course] = []
        await whoAmI(prefs: &prefs)
        await onProgress("尝试 App 接口（一次拿全部作业）…", 8)
        let gas = await gasTasks()
        if !gas.isEmpty {
            source = "app"
            out.append(contentsOf: gas)
        } else {
            source = "web"
            await onProgress("App 接口不通，改走网页接口…", 8)
            await warmup()
            cs = await courses()
            if !cs.isEmpty {
                for idx in cs.indices {
                    if riskBlocked { break }
                    await onProgress("课程 \(idx + 1)/\(cs.count)：\(cs[idx].name)", 10 + (idx + 1) * 50 / max(1, cs.count))
                    _ = await middle(&cs[idx])
                    let ws = await works(cs[idx])
                    out.append(contentsOf: ws)
                    await pace()
                }
            }
        }
        if !riskBlocked {
            await onProgress("再翻一下课程通知，补漏…", 62)
            await mergeNotices(into: &out)
        }
        Self.dedupeAssignments(&out)
        await CourseNamer.refine(prefs: &prefs, courses: cs, assignments: &out)
        LogStore.shared.i("fetchAll total: \(out.count) source=\(source)")
        return out
    }

    private func urlEncode(_ s: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}
