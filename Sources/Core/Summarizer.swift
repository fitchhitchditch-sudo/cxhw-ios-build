import Foundation

enum Summarizer {
    static let nagFallback: [String] = [
        "还剩 {left}，现在打开文档还来得及。",
        "还剩 {left}，别人已经动笔了，你还在等什么？",
        "还剩 {left}，再拖下去就真写不完了。",
        "还剩 {left}，别人这门课都预习完了，就你还没开始。",
        "只剩 {left}，你确定要拖到最后一分钟？",
        "只剩 {left}，现在关掉短视频，还来得及。",
        "只剩 {left}，群里在问答案的人不是别人，就是你。",
        "只剩 {left}，你想交还是想挂？自己选。",
        "最后 {left}，别人都交了，你还在看这条通知。",
        "最后 {left}，现在不写，今晚就别睡了。",
        "最后 {left}，立刻打开文档，别再看手机了。",
        "最后 {left}，现在、马上、开始写。"
    ]

    private static let praiseStyles: [String] = [
        "傲娇但真心佩服的直系学长：嘴上淡淡的，细节里藏着认可",
        "深夜并肩肝作业的搭子：有画面感、接地气、像刚合上笔盖的击掌",
        "幽默脱口秀点评员：用一句轻巧有趣的比喻夸他这次的执行力",
        "冷静的数据复盘派：结合提前时长和连续记录，客观点出他正在建立的复利",
        "温柔细腻的书桌旁白：带一点文学感，肯定这份不被催促的自律",
        "热血电竞解说腔：把按时交作业解说成一次漂亮的提前拆塔/精准运营",
        "惜字如金的学术大佬：短促、克制、有分量，让人看完心里暗爽"
    ]

    private static let cheatStyles: [String] = [
        "黑色幽默反讽：笑里藏刀，点破「骗过了进度条，骗不过期末卷」",
        "恨铁不成钢的室友摊牌：直白、戳心，像同寝室的人实在看不下去了",
        "冷静现实派解剖：不吼不叫，只把考场翻车和习惯性逃避的账算清楚",
        "未来自己的穿越忠告：站在毕业前夜回头看此刻敷衍的一页作业",
        "犀利反问直击逃避：用一连串精准问题让他自己答不上来",
        "毒舌但靠谱的学霸：嫌弃他抄，同时甩出一个立刻能动手的补救步骤"
    ]

    private static let fakeStyles: [String] = [
        "一眼识破的毒舌侦探：像拆穿拙劣魔术一样点出这张图不对题",
        "哭笑不得的吐槽搭档：调侃他连糊弄都懒得找张像样的图",
        "冷面无情的考官：简短有力，直接打回重拍",
        "戏剧感拉满的抓包现场：调侃他试图对 AI 施展障眼法失败",
        "恨铁不成钢的直球提醒：戳破自欺欺人，催他去拍真正写完的那页"
    ]

    private static let praisePool: [String] = [
        "这条真写完了。你已经连续交上来了，别让这条断了，接着来。",
        "写完了就是写完了，谁也拿不走。你手上正在攒一种别人没有的东西：能坐得住。",
        "这次比截止早不少。你不是运气好，是你提前动手了，下次照这么干。",
        "又清掉一条。你现在做的事很朴素——交作业，但能一直交的人没几个。",
        "这条完成得漂亮。别急着庆祝，打开下一条，趁这股劲还在。",
        "你正在把「写作业」从一件难事变成一件顺手的事，这比单次分数值钱。"
    ]

    private static let cheatPool: [String] = [
        "不是自己写的也敢点完成？这点作业都要靠别人，以后那么多难关你拿什么过？",
        "抄来的答案交上去又怎样，考场上你写得出来吗？你就想这么浑浑噩噩把大学混完？",
        "别人在往前走，你在拿别人的答案凑数。这么点东西都完不成，以后更难的怎么办？",
        "这点作业都不想自己写，还谈什么出息？把照片删了，重新写。",
        "你可以糊弄过去这一条，但糊弄不过下一次考试。现在就自己重做。",
        "别人都在往前跑，你还在找捷径。这道题自己啃下来，比抄十遍有用。"
    ]

    private static let fakePool: [String] = [
        "这张照片跟这份作业没关系。拿它来点完成，骗得了谁？自欺欺人，回去重拍。",
        "拍张桌子、拍张别的科就想蒙过去？你自己心里清楚。回去把这张作业写完再拍。",
        "你连照片都懒得拍对，还谈什么完成。别糊弄自己了，重新来。",
        "这不是你这份作业。糊弄一次就有第二次，现在停下，去把题做了。",
        "这张不算。你可以再糊弄，但成绩不会陪你演。回去写。"
    ]

    static func summarize(_ prefs: AppPreferences, assignment: Assignment) async -> String {
        guard prefs.llmEnabled else { return "" }
        var src = assignment.detail
        if src.trimmingCharacters(in: .whitespacesAndNewlines).count < 30 {
            src = assignment.name
        }
        guard src.trimmingCharacters(in: .whitespacesAndNewlines).count >= 5 else { return "" }
        if src.count > 6000 { src = String(src.prefix(6000)) }

        let dlText = assignment.deadlineMs > 0 ? Parse.fmtDateTime(assignment.deadlineMs) : "未写明"
        let user = """
        下面是老师布置的作业（学习通网页正文，可能混着按钮文字）。只输出「要做什么 + 交什么/格式要求」，最多 4 行、不超过 120 字：
        - 不要写：附件能打开几次、运行环境或软件版本、平台介绍、「原文有没有写明」这类判断；
        - 若原文没有可执行的要求，就输出空字符串，不要自己解释。

        【课程】\(assignment.courseName)
        【作业名】\(assignment.name)
        【截止】\(dlText)
        【原文】
        \(src)
        """
        let raw = await chat(
            prefs,
            system: "你是中国大学生的作业整理助手。输出简体中文，只写能直接照着做的事，不要客套话，不要编造原文没有的信息。",
            user: user,
            maxTokens: 700,
            temperature: 0.2
        )
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || Parse.looksLikeNoise(text) {
            return ""
        }
        return text.count > 200 ? String(text.prefix(200)) + "…" : text
    }

    static func identifyCourses(_ prefs: AppPreferences, candidates: [String], hints: [String]) async -> [String: String] {
        guard prefs.llmEnabled, !candidates.isEmpty else { return [:] }
        var sb = ""
        for (idx, c) in candidates.enumerated() {
            let trimmed = c.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            sb += "\(idx + 1). \(trimmed)"
            if idx < hints.count {
                let h = hints[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                if !h.isEmpty {
                    sb += "　（该组作业：\(h)）"
                }
            }
            sb += "\n"
        }
        guard !sb.isEmpty else { return [:] }

        let user = """
        下面是学习通页面里抓到的「课程相关文字」，每行格式为：序号. 文字（可能带该组作业名）。
        文字可能是：课程名、任课老师姓名、通知横幅（如「功能升级通知」「在线学习诚信承诺书」）、按钮文字。
        请为每一行判断真正的课程名并输出，规则：
        1) 每行输出「序号. 结果」，不要输出别的解释；
        2) 如果该文字本来就是课程名，原样输出；
        3) 如果文字只有 2~4 个汉字、像老师名，**不要原样输出老师名**：请根据括号里的作业名推断科目，输出教材式的课程名，例如作业有「二烯烃+周环反应」→「有机化学」、「普通物理」「力学」「电磁学」→「普通物理（理工版）」、「Python」「数据科学」→「Python与数据科学实践」；推断不出就输出 -；
        4) 如果是通知/横幅/按钮文字，同样按括号里的作业名推断，推断不出输出 -；
        5) 课程名保持简短（最多 20 字），不要加书名号，不要带「老师」「任课」等字样。

        \(sb)
        """
        let reply = await chat(
            prefs,
            system: "你是学习通（超星）课程名识别助手，熟悉中国大学课程命名（如「高等数学（同济版）B（1）」「有机化学（1/2）」「普通物理（理工版）」）。只输出编号和结果。",
            user: user,
            maxTokens: 800,
            temperature: 0.2
        )
        return parseCourseMap(reply: reply, candidates: candidates)
    }

    static func parseCourseMap(reply: String, candidates: [String]) -> [String: String] {
        var out: [String: String] = [:]
        guard !reply.isEmpty, !candidates.isEmpty else { return out }
        let pairs: [(String, String)] = [
            ("\"", "\""), ("'", "'"), ("“", "”"), ("‘", "’"),
            ("《", "》"), ("「", "」"), ("『", "』"), ("【", "】"), ("〔", "〕"), ("（", "）")
        ]
        for line in reply.components(separatedBy: CharacterSet.newlines) {
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty,
                  let groups = Parse.firstGroups(t, pattern: "^\\s*(\\d{1,3})\\s*[.、|:：)]\\s*(.{0,40})$"),
                  let idx = Int(groups[1]).map({ $0 - 1 }),
                  idx >= 0, idx < candidates.count else { continue }
            let raw = candidates[idx].trimmingCharacters(in: .whitespacesAndNewlines)
            var v = groups[2].trimmingCharacters(in: .whitespacesAndNewlines)
            var changed = true
            while changed && v.count >= 2 {
                changed = false
                for (l, r) in pairs where v.hasPrefix(l) && v.hasSuffix(r) && v.count >= l.count + r.count {
                    v = String(v.dropFirst(l.count).dropLast(r.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                    changed = true
                }
            }
            if v == "-" || v == "—" || v == "－" || v.isEmpty {
                v = ""
            }
            if v.count > 20 { v = String(v.prefix(20)) }
            out[raw] = v
        }
        return out
    }

    static func nagLines(_ prefs: AppPreferences, course: String, name: String, deadlineMs: Int64) async -> [String] {
        guard prefs.llmEnabled else { return nagFallback }
        let dlText = deadlineMs > 0 ? Parse.fmtDateTime(deadlineMs) : "未写明"
        let user = """
        作业：《\(name.trimmingCharacters(in: .whitespacesAndNewlines))》
        课程：\(course.trimmingCharacters(in: .whitespacesAndNewlines))
        截止：\(dlText)
        \(StatsManager.contextPrompt(prefs: prefs))
        请写 12 条手机通知文案，按离截止还剩的时间分 6 档，每档 2 条：
        第 1 档（还剩 3~8 小时）不耐烦；第 2 档（1~3 小时）开始催；第 3 档（30~60 分钟）施压；第 4 档（15~30 分钟）用同伴对比和最后通牒；第 5 档（5~15 分钟）近乎吼；第 6 档（5 分钟内）最后通牒。
        要求：每条 ≤30 个字；可用 {left} 占位剩余时间；学多邻国那种阴阳怪气 + 同龄人对比（「别人已经…」「就你还没…」「这门课就你没动」）；不骂脏话、不人身攻击、最多一个 emoji；
        只输出 12 行，每行以「1. 」这样的序号开头，不要解释。
        """
        let text = await chat(
            prefs,
            system: "你是学生手机里的作业催命通知写手，风格短、狠、具体，像多邻国猫头鹰：阴阳怪气、拿同伴对比，但不脏、不侮辱人格。只输出清单，不要客套。",
            user: user,
            maxTokens: 700,
            temperature: 0.9
        )
        var out: [String] = []
        for raw in text.components(separatedBy: CharacterSet.newlines) {
            var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !s.isEmpty else { continue }
            s = Parse.regexReplace(s, pattern: "^\\d{1,2}\\s*[\\.、,，:：\\)]\\s*", with: "")
            s = Parse.regexReplace(s, pattern: "^[-*·]\\s*", with: "")
            guard s.count >= 4 else { continue }
            if s.count > 40 { s = String(s.prefix(40)) }
            out.append(s)
            if out.count >= 12 { break }
        }
        return out.count >= 8 ? out : nagFallback
    }

    static func proofRelated(
        _ prefs: AppPreferences,
        course: String,
        name: String,
        detail: String,
        ocr: String
    ) async -> Bool {
        let text = ocr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 6 else { return false }
        guard prefs.llmEnabled else {
            return keywordRelated(course: course, name: name, detail: detail, ocr: text)
        }
        let user = """
        作业：《\(name.trimmingCharacters(in: .whitespacesAndNewlines))》
        课程：\(course.trimmingCharacters(in: .whitespacesAndNewlines))
        作业要求片段：\(String(detail.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600)))
        学生拍照识别出的文字：
        \(String(text.prefix(1500)))
        只回答一个词：相关 或 无关。判断标准：这段文字是不是在解答/完成这门课的这份作业（有题目、步骤、答案、公式、笔记都算相关；只拍到桌面、其他科作业、聊天记录、空白算无关）。
        """
        let r = await chat(
            prefs,
            system: "你是严格但公正的作业审核员，只输出「相关」或「无关」两个词之一。",
            user: user,
            maxTokens: 16,
            temperature: 0.2
        )
        let t = r.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.contains("无关") { return false }
        if t.contains("相关") { return true }
        return keywordRelated(course: course, name: name, detail: detail, ocr: text)
    }

    private static func keywordRelated(course: String, name: String, detail: String, ocr: String) -> Bool {
        let src = "\(course) \(name) \(detail)".replacingOccurrences(of: " ", with: "")
        guard src.count >= 2 else { return false }
        let chars = Array(src.prefix(120))
        var hit = 0
        for i in 0..<(chars.count - 1) {
            let bi = String([chars[i], chars[i + 1]])
            if bi.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 { continue }
            if ocr.contains(bi) {
                hit += 1
                if hit >= 2 { return true }
            }
        }
        return false
    }

    private static func timePeriod() -> String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case ..<5: return "凌晨"
        case ..<8: return "清晨"
        case ..<12: return "上午"
        case ..<14: return "中午"
        case ..<18: return "下午"
        case ..<22: return "晚上"
        default: return "深夜"
        }
    }

    static func proofPraise(_ prefs: AppPreferences, name: String, earlyMs: Int64) async -> String {
        let fallback = praisePool.randomElement() ?? praisePool[0]
        guard prefs.llmEnabled else { return fallback }
        let style = praiseStyles.randomElement() ?? praiseStyles[0]
        let h = earlyMs / 3_600_000
        let timing: String
        if earlyMs <= 0 {
            timing = "压哨刚到截止完成"
        } else if h >= 48 {
            timing = "足足提前 \(h / 24) 天 \(h % 24) 小时完成"
        } else if h >= 1 {
            timing = "提前 \(h) 小时完成"
        } else {
            timing = "提前 \(max(1, earlyMs / 60_000)) 分钟卡点完成"
        }
        let user = """
        作业：《\(name.trimmingCharacters(in: .whitespacesAndNewlines))》
        当前时段：\(timePeriod())
        完成节奏：\(timing)
        \(StatsManager.contextPrompt(prefs: prefs))
        本次指定人设与风格：\(style)
        要求：
        1) 写 45~85 字的第二人称评价，务必结合这份作业名、当前时段、提前幅度或连续记录里的具体细节；
        2) 禁用套话开头（禁止出现「你真棒」「做得不错」「继续加油」「这条真写完了」）；
        3) 如果压哨完成，调侃一句「极限操作」并顺带提醒下次留点余量；提前很多就给出有新意的赞叹；
        4) 直接输出正文，不要加引号、不要写人设名。
        """
        let r = await chat(
            prefs,
            system: "你是一位文风鲜活、绝不重复自己的大学学习搭档，擅长根据不同人设写出有画面感和记忆点的短评。",
            user: user,
            maxTokens: 260,
            temperature: 0.95
        )
        let trimmed = r.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 8 ? String(trimmed.prefix(150)) : fallback
    }

    static func proofScoldCheat(_ prefs: AppPreferences, name: String) async -> String {
        let fallback = cheatPool.randomElement() ?? cheatPool[0]
        guard prefs.llmEnabled else { return fallback }
        let style = cheatStyles.randomElement() ?? cheatStyles[0]
        let user = """
        作业：《\(name.trimmingCharacters(in: .whitespacesAndNewlines))》（当前时段：\(timePeriod())）。
        学生上传了作业照片，但承认不是自己独立完成的。
        本次指定角度：\(style)
        要求：
        1) 写 50~90 字，语气锋利、有真实痛感，切忌说教套话（禁止用「你骗的不是这个App」这种老梗）；
        2) 结尾必须给一个极具体的立刻行动（例如「合上答案，挑最难那道自己推一遍」）；
        3) 不骂脏话、不侮辱人格，直接输出正文，不加引号。
        """
        let r = await chat(
            prefs,
            system: "你是擅长一针见血点醒拖延/抄作业大学生的毒舌导师，每次切入角度都全新，锋利但有分寸。",
            user: user,
            maxTokens: 280,
            temperature: 0.95
        )
        let trimmed = r.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 8 ? String(trimmed.prefix(160)) : fallback
    }

    static func proofScoldFake(_ prefs: AppPreferences, name: String) async -> String {
        let fallback = fakePool.randomElement() ?? fakePool[0]
        guard prefs.llmEnabled else { return fallback }
        let style = fakeStyles.randomElement() ?? fakeStyles[0]
        let user = """
        作业：《\(name.trimmingCharacters(in: .whitespacesAndNewlines))》（当前时段：\(timePeriod())）。
        学生上传的照片经 OCR 识别与这份作业完全无关。
        本次指定风格：\(style)
        要求：写 35~70 字，鲜活拆穿他在拿无关图片糊弄，催他去拍真正写完的那页；不骂脏话、不侮辱人格，别套模板，直接输出正文。
        """
        let r = await chat(
            prefs,
            system: "你是眼光毒辣又有点幽默感的作业审核员，专治拿无关图片糊弄过关。",
            user: user,
            maxTokens: 220,
            temperature: 0.95
        )
        let trimmed = r.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 8 ? String(trimmed.prefix(130)) : fallback
    }

    static func cheerForWidget(_ prefs: AppPreferences, course: String, name: String, deadlineMs: Int64) async -> String {
        let local = StatsManager.localCheer(prefs: prefs, nearestDeadlineMs: deadlineMs)
        guard prefs.llmEnabled else { return local }
        let cPart = course.isEmpty ? "" : "（\(course)）"
        let dlPart = deadlineMs > 0 ? Parse.fmtDateTime(deadlineMs) : "未知"
        let user = """
        作业：《\(name)》\(cPart)
        当前时段：\(timePeriod())
        \(StatsManager.contextPrompt(prefs: prefs))
        最近一条截止：\(dlPart)
        写一句话放在桌面小组件右半边催他去写作业：≤28 字，结合时段、连续天数和还剩多久，有趣、鲜活、不老套，越接近截止越急、提前越多越俏皮；最多一个 emoji。只输出这句话。
        """
        let r = await chat(
            prefs,
            system: "你是他手机桌面上那个有梗、嘴替感拉满的催作业搭子，话短、准、不重复。",
            user: user,
            maxTokens: 90,
            temperature: 0.9
        )
        let trimmed = r.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 6 ? String(trimmed.prefix(40)) : local
    }

    private static func chat(
        _ prefs: AppPreferences,
        system: String,
        user: String,
        maxTokens: Int,
        temperature: Double
    ) async -> String {
        let key = prefs.effectiveLlmKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.count >= 8 else { return "" }
        var base = prefs.llmBase.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.hasSuffix("/") { base.removeLast() }
        if !base.hasSuffix("/chat/completions") { base += "/chat/completions" }

        let payload: [String: Any] = [
            "model": prefs.llmModel,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ],
            "temperature": temperature,
            "max_tokens": maxTokens,
            "stream": false
        ]
        guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
              let jsonStr = String(data: jsonData, encoding: .utf8) else { return "" }

        let resp = await ChaoxingHTTP.postJson(base, bearer: key, json: jsonStr)
        guard resp.isOk,
              let data = resp.body.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let firstChoice = choices.first,
              let msg = firstChoice["message"] as? [String: Any],
              let content = msg["content"] as? String else {
            if !resp.isOk { LogStore.shared.w("llm: \(resp.brief)") }
            return ""
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
