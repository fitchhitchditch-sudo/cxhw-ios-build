import EventKit
import Foundation

enum CalendarSyncer {
    static let footer = "——学习通作业助手"
    static let manualFooterTag = "（手动添加）"
    static let eventDurationSeconds: TimeInterval = 30 * 60

    static let sharedStore = EKEventStore()

    static func hasAccess() -> Bool {
        let st = EKEventStore.authorizationStatus(for: .event)
        return st == .fullAccess || st == .writeOnly
    }

    static func requestAccess() async -> Bool {
        let st = EKEventStore.authorizationStatus(for: .event)
        if st == .fullAccess || st == .writeOnly {
            return true
        }
        do {
            return try await sharedStore.requestFullAccessToEvents()
        } catch {
            LogStore.shared.w("calendar auth failed: \(error.localizedDescription)")
            return false
        }
    }

    static func writableCalendars() -> [EKCalendar] {
        sharedStore.calendars(for: .event).filter { $0.allowsContentModifications }
    }

    static func pickWritableCalendar(preferredId: String) -> EKCalendar? {
        let all = writableCalendars()
        if !preferredId.isEmpty, let hit = all.first(where: { $0.calendarIdentifier == preferredId }) {
            return hit
        }
        if let appCal = all.first(where: { $0.title == "学习通作业" }) {
            return appCal
        }
        if let def = sharedStore.defaultCalendarForNewEvents, def.allowsContentModifications {
            return def
        }
        return all.first
    }

    static func getOrCreateWritableCalendar(preferredId: String) -> EKCalendar? {
        if !preferredId.isEmpty,
           let hit = writableCalendars().first(where: { $0.calendarIdentifier == preferredId }) {
            return hit
        }
        if let existing = writableCalendars().first(where: { $0.title == "学习通作业" }) {
            return existing
        }
        // Try creating a dedicated calendar under iCloud or Local source
        let sources = sharedStore.sources
        let chosenSource = sources.first(where: { $0.sourceType == .calDAV })
            ?? sources.first(where: { $0.sourceType == .local })
            ?? sharedStore.defaultCalendarForNewEvents?.source
        if let src = chosenSource {
            let cal = EKCalendar(for: .event, eventStore: sharedStore)
            cal.title = "学习通作业"
            cal.source = src
            do {
                try sharedStore.saveCalendar(cal, commit: true)
                return cal
            } catch {
                LogStore.shared.w("create calendar failed: \(error.localizedDescription)")
            }
        }
        return pickWritableCalendar(preferredId: preferredId)
    }

    static func courseName(for a: Assignment) -> String {
        let c = Parse.oneLine(a.courseName)
        if c.isEmpty || Parse.regexMatchesExact(c, pattern: "^(课程|章节)?\\s*\\d{3,}$") {
            return "学习通"
        }
        return c
    }

    static func buildTitle(course: String, deadlineMs: Int64) -> String {
        var c = Parse.oneLine(course)
        if c.isEmpty || Parse.regexMatchesExact(c, pattern: "^(课程|章节)?\\s*\\d{3,}$") {
            c = "学习通"
        }
        if c.count > 24 { c = String(c.prefix(24)) }
        return "\(c)-\(Parse.fmtMonthDay(deadlineMs))-\(Parse.fmtTime(deadlineMs))"
    }

    static func buildTitle(for a: Assignment) -> String {
        buildTitle(course: courseName(for: a), deadlineMs: a.deadlineMs)
    }

    static func buildDescription(for a: Assignment) -> String {
        var lines: [String] = [
            "科目：\(courseName(for: a))",
            "作业：\(Parse.oneLine(a.name))",
            "截止：\(Parse.fmtDateTime(a.deadlineMs))"
        ]
        let status = Parse.oneLine(a.status)
        if !status.isEmpty && status != "未交" {
            lines.append("状态：\(status)")
        }
        var sum = a.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if sum.count > 200 { sum = String(sum.prefix(200)) + "…" }
        if !Parse.looksLikeNoise(sum) {
            lines.append("\n【要点】\n\(sum)")
        }
        var clean = Parse.cleanDetailText(a.detail)
        if !clean.isEmpty {
            if clean.count > 600 { clean = String(clean.prefix(600)) + "…" }
            lines.append("\n【作业内容】\n\(clean)")
        } else {
            lines.append("\n【作业内容】\n（网页里没写具体要求；点开学习通这条作业看附件或老师发的图片）")
        }
        lines.append("\n\(footer)")
        return lines.joined(separator: "\n")
    }

    static func keyOf(_ a: Assignment) -> String {
        let w = a.workId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !w.isEmpty {
            return "\(a.courseId)|\(w)"
        }
        return "K" + String(abs("\(a.courseName)|\(a.name)|\(a.deadlineMs)".hashValue), radix: 16)
    }

    // MARK: - Sync & CRUD

    static func sync(
        assignments: [Assignment],
        prefs: inout AppPreferences,
        writeToSystemCalendar: Bool,
        cleanFullSync: Bool = false,
        source: String = "",
        fetchedCourseIds: Set<String> = [],
        onProgress: @escaping @Sendable (String) async -> Void
    ) async -> SyncResult {
        var res = SyncResult()
        res.foundCount = assignments.count

        var targetCal: EKCalendar? = nil
        if writeToSystemCalendar {
            let ok = await requestAccess()
            if ok {
                targetCal = getOrCreateWritableCalendar(preferredId: prefs.calendarIdentifier)
                if let targetCal {
                    prefs.calendarIdentifier = targetCal.calendarIdentifier
                    prefs.calendarTitle = targetCal.title
                }
            } else {
                res.error = "没有可写日历权限"
            }
        }

        let remindDays = prefs.sortedRemindDays
        let oldMap = prefs.syncMap
        var newMap: [String: SyncEntry] = [:]

        for (idx, a) in assignments.enumerated() {
            await onProgress("处理作业 \(idx + 1)/\(assignments.count)：\(a.titlePart)")
            let key = keyOf(a)
            let old = oldMap[key]

            if let old, old.userEdited {
                newMap[key] = old
                continue
            }

            var entry = SyncEntry(
                key: key,
                workId: a.workId.trimmingCharacters(in: .whitespacesAndNewlines),
                courseId: a.courseId.trimmingCharacters(in: .whitespacesAndNewlines),
                eventIdentifier: old?.eventIdentifier ?? "",
                deadlineMs: a.deadlineMs,
                title: buildTitle(for: a),
                name: a.name,
                course: courseName(for: a),
                status: Parse.oneLine(a.status),
                cover: a.cover,
                userEdited: false,
                plannedMs: old?.plannedMs ?? 0,
                detail: a.detail,
                summary: a.summary,
                url: a.url,
                note: old?.note ?? ""
            )

            if let cal = targetCal {
                let title = entry.title
                let desc = buildDescription(for: a)
                let startDate = Date(timeIntervalSince1970: Double(a.deadlineMs) / 1000.0)
                let endDate = startDate.addingTimeInterval(eventDurationSeconds)

                var updated = false
                if !entry.eventIdentifier.isEmpty, let existing = sharedStore.event(withIdentifier: entry.eventIdentifier) {
                    existing.calendar = cal
                    existing.title = title
                    existing.notes = desc
                    existing.startDate = startDate
                    existing.endDate = endDate
                    applyAlarms(to: existing, days: remindDays)
                    do {
                        try sharedStore.save(existing, span: .thisEvent, commit: true)
                        res.updatedCount += 1
                        updated = true
                    } catch {
                        LogStore.shared.w("calendar update failed: \(error.localizedDescription)")
                    }
                }

                if !updated {
                    let ev = EKEvent(eventStore: sharedStore)
                    ev.calendar = cal
                    ev.title = title
                    ev.notes = desc
                    ev.startDate = startDate
                    ev.endDate = endDate
                    applyAlarms(to: ev, days: remindDays)
                    do {
                        try sharedStore.save(ev, span: .thisEvent, commit: true)
                        entry.eventIdentifier = ev.eventIdentifier
                        res.createdCount += 1
                    } catch {
                        res.failedCount += 1
                        LogStore.shared.w("calendar create failed: \(error.localizedDescription)")
                    }
                }
            }
            newMap[key] = entry
        }

        // Reconcile old entries accurately: prune completed, expired, or vanished entries on a clean full sync
        let now = Parse.nowMs()
        for (k, v) in oldMap where newMap[k] == nil {
            if StatsManager.hasKey(prefs, key: k) {
                await deleteEventAndNag(prefs: &prefs, key: k, eventIdentifier: v.eventIdentifier)
                continue
            }
            if v.isManual {
                newMap[k] = v
                continue
            }
            if v.deadlineMs > 0 && v.deadlineMs < now - 24 * 3600 * 1000 {
                await deleteEventAndNag(prefs: &prefs, key: k, eventIdentifier: v.eventIdentifier)
                continue
            }
            let covered = cleanFullSync && (source == "app" || (!v.courseId.isEmpty && fetchedCourseIds.contains(v.courseId)))
            if covered {
                await deleteEventAndNag(prefs: &prefs, key: k, eventIdentifier: v.eventIdentifier)
                LogStore.shared.i("prune vanished entry on clean full sync: \(k)")
                continue
            }
            newMap[k] = v
        }
        prefs.syncMap = newMap
        return res
    }

    private static func deleteEventAndNag(prefs: inout AppPreferences, key: String, eventIdentifier: String) async {
        if !eventIdentifier.isEmpty, hasAccess(),
           let ev = sharedStore.event(withIdentifier: eventIdentifier) {
            try? sharedStore.remove(ev, span: .thisEvent, commit: true)
        }
        await ReminderManager.forget(prefs: &prefs, key: key)
    }

    static func createManual(
        prefs: inout AppPreferences,
        course: String,
        name: String,
        deadlineMs: Int64,
        note: String
    ) async -> String {
        let trimmedCourse = course.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = buildTitle(course: trimmedCourse, deadlineMs: deadlineMs)
        let key = "manual:\(deadlineMs):\(abs(trimmedName.hashValue))"

        var eventId = ""
        if prefs.writeCalendar && (await requestAccess()),
           let cal = getOrCreateWritableCalendar(preferredId: prefs.calendarIdentifier) {
            let ev = EKEvent(eventStore: sharedStore)
            ev.calendar = cal
            ev.title = title
            let start = Date(timeIntervalSince1970: Double(deadlineMs) / 1000.0)
            ev.startDate = start
            ev.endDate = start.addingTimeInterval(eventDurationSeconds)
            var descLines = ["作业：\(trimmedName)", "截止：\(Parse.fmtDateTime(deadlineMs))"]
            if !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                descLines.append("\n备注：\n\(note.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
            descLines.append("\n\(footer)\(manualFooterTag)")
            ev.notes = descLines.joined(separator: "\n")
            applyAlarms(to: ev, days: prefs.sortedRemindDays)
            if let _ = try? sharedStore.save(ev, span: .thisEvent, commit: true) {
                eventId = ev.eventIdentifier
                prefs.calendarIdentifier = cal.calendarIdentifier
                prefs.calendarTitle = cal.title
            }
        }

        let entry = SyncEntry(
            key: key,
            eventIdentifier: eventId,
            deadlineMs: deadlineMs,
            title: title,
            name: trimmedName,
            course: trimmedCourse.isEmpty ? "学习通" : trimmedCourse,
            status: "手动添加",
            cover: "",
            userEdited: true,
            plannedMs: 0,
            detail: note,
            summary: "",
            url: "",
            note: note
        )
        prefs.syncMap[key] = entry
        LogStore.shared.i("manual created key=\(key)")
        return key
    }

    static func updateEntry(
        prefs: inout AppPreferences,
        key: String,
        course: String,
        name: String,
        deadlineMs: Int64,
        note: String
    ) async {
        guard var entry = prefs.syncMap[key] else { return }
        let cTrim = course.trimmingCharacters(in: .whitespacesAndNewlines)
        let nTrim = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let newTitle = buildTitle(course: cTrim, deadlineMs: deadlineMs)

        entry.course = cTrim.isEmpty ? "学习通" : cTrim
        entry.name = nTrim
        entry.deadlineMs = deadlineMs
        entry.title = newTitle
        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.userEdited = true
        if entry.plannedMs >= deadlineMs {
            entry.plannedMs = 0
        }

        if !entry.eventIdentifier.isEmpty, hasAccess(),
           let ev = sharedStore.event(withIdentifier: entry.eventIdentifier) {
            ev.title = newTitle
            let start = Date(timeIntervalSince1970: Double(deadlineMs) / 1000.0)
            ev.startDate = start
            ev.endDate = start.addingTimeInterval(eventDurationSeconds)
            var lines = [
                "科目：\(entry.course)",
                "作业：\(nTrim)",
                "截止：\(Parse.fmtDateTime(deadlineMs))"
            ]
            if !entry.note.isEmpty { lines.append("\n【备注】\n\(entry.note)") }
            if !entry.summary.isEmpty { lines.append("\n【要点】\n\(entry.summary)") }
            lines.append("\n\(footer)")
            ev.notes = lines.joined(separator: "\n")
            applyAlarms(to: ev, days: prefs.sortedRemindDays)
            try? sharedStore.save(ev, span: .thisEvent, commit: true)
        }

        prefs.syncMap[key] = entry
    }

    /// 计划写完时间硬校验：绝不允许晚于或等于截止时间。
    static func setPlanned(prefs: inout AppPreferences, key: String, planMs: Int64) async -> Bool {
        guard var entry = prefs.syncMap[key] else { return false }
        if planMs <= 0 {
            entry.plannedMs = 0
            prefs.syncMap[key] = entry
            await ReminderManager.forget(prefs: &prefs, key: key)
            return true
        }
        if entry.deadlineMs > 0 && planMs >= entry.deadlineMs {
            LogStore.shared.w("setPlanned rejected: plan >= deadline")
            return false
        }
        entry.plannedMs = planMs
        entry.userEdited = true
        prefs.syncMap[key] = entry
        await ReminderManager.schedulePlan(prefs: &prefs, key: key, course: entry.course, name: entry.effectiveDisplayName, planMs: planMs)
        return true
    }

    @discardableResult
    static func completeSynced(prefs: inout AppPreferences, assignment: Assignment) async -> Bool {
        await removeAllMatching(prefs: &prefs, assignment: assignment, recordStats: true)
    }

    @discardableResult
    static func removeExpiredOrStale(prefs: inout AppPreferences, assignment: Assignment) async -> Bool {
        await removeAllMatching(prefs: &prefs, assignment: assignment, recordStats: false)
    }

    private static func removeAllMatching(prefs: inout AppPreferences, assignment: Assignment, recordStats: Bool) async -> Bool {
        let exactKey = keyOf(assignment)
        let aWid = assignment.workId.trimmingCharacters(in: .whitespacesAndNewlines)
        let aCourse = Parse.oneLine(assignment.courseName)
        let aName = Parse.oneLine(assignment.name)
        let bareA = ChaoxingClient.bare(aName)
        let isNoticeA = assignment.status == "通知"

        var matchedKeys: [String] = []
        var primaryEntry: SyncEntry?

        for (k, v) in prefs.syncMap where !v.isManual {
            let vCourse = Parse.oneLine(v.course)
            let bareVName = ChaoxingClient.bare(v.name)
            let isNoticeV = v.status == "通知"

            var hit = k == exactKey
            if !hit && !isNoticeA && !isNoticeV && !aWid.isEmpty && aWid == v.workId {
                hit = true
            }
            let sameCourse = !aCourse.isEmpty && (
                aCourse == vCourse || v.title.hasPrefix(aCourse + "-") || ChaoxingClient.courseNameScore(vCourse, seg: nil) < 0
            )
            let sameDl = assignment.deadlineMs > 0 && v.deadlineMs > 0 && abs(v.deadlineMs - assignment.deadlineMs) <= 120_000
            if !hit && sameDl && (sameCourse || isNoticeV || aCourse.isEmpty || vCourse.isEmpty) {
                hit = true
            }
            if !hit && sameCourse && !bareA.isEmpty {
                if !bareVName.isEmpty {
                    hit = bareA == bareVName || (bareA.count >= 3 && bareVName.count >= 3 && (bareA.contains(bareVName) || bareVName.contains(bareA)))
                } else if bareA.count >= 3 {
                    hit = v.title.replacingOccurrences(of: " ", with: "").contains(bareA)
                }
            }
            if hit {
                matchedKeys.append(k)
                if primaryEntry == nil || k == exactKey {
                    primaryEntry = v
                }
            }
        }

        guard let entry = primaryEntry, !matchedKeys.isEmpty else { return false }
        let primaryKey = matchedKeys.contains(exactKey) ? exactKey : matchedKeys[0]
        let dl = assignment.deadlineMs > 0 ? assignment.deadlineMs : entry.deadlineMs
        let title = aName.isEmpty ? entry.effectiveDisplayName : aName
        let course = aCourse.isEmpty ? entry.course : aCourse

        for mk in matchedKeys {
            await markDone(prefs: &prefs, key: mk)
        }
        if recordStats && !StatsManager.hasKey(prefs, key: primaryKey) {
            StatsManager.record(
                prefs: &prefs,
                key: primaryKey,
                title: title,
                course: course,
                deadlineMs: dl,
                independent: true,
                related: true,
                imagePath: "",
                message: "同步识别到已在学习通提交，自动划掉并计入评分"
            )
        }
        LogStore.shared.i("\(recordStats ? "auto completed" : "auto expired") from sync: \(matchedKeys)")
        return true
    }

    static func markDone(prefs: inout AppPreferences, key: String) async {
        var keysToRemove = [key]
        if let target = prefs.syncMap[key], target.deadlineMs > 0 {
            let tCourse = Parse.oneLine(target.course)
            for (k, v) in prefs.syncMap where k != key && !v.isManual && v.status == "通知" && v.deadlineMs > 0 {
                let vc = Parse.oneLine(v.course)
                if abs(v.deadlineMs - target.deadlineMs) <= 120_000 && (tCourse.isEmpty || vc.isEmpty || tCourse == vc) {
                    keysToRemove.append(k)
                }
            }
        }
        for rk in keysToRemove {
            if let entry = prefs.syncMap[rk], !entry.eventIdentifier.isEmpty, hasAccess(),
               let ev = sharedStore.event(withIdentifier: entry.eventIdentifier) {
                try? sharedStore.remove(ev, span: .thisEvent, commit: true)
            }
            prefs.syncMap.removeValue(forKey: rk)
            await ReminderManager.forget(prefs: &prefs, key: rk)
        }
    }

    static func deleteOne(prefs: inout AppPreferences, key: String) async {
        await markDone(prefs: &prefs, key: key)
    }

    static func renameCourse(prefs: inout AppPreferences, oldCourse: String, newCourse: String) -> Int {
        let oc = Parse.oneLine(oldCourse)
        let nc = Parse.oneLine(newCourse)
        guard !oc.isEmpty, !nc.isEmpty, oc != nc else { return 0 }
        var count = 0
        for (k, var entry) in prefs.syncMap where !entry.isManual && entry.course == oc {
            entry.course = nc
            entry.title = buildTitle(course: nc, deadlineMs: entry.deadlineMs)
            entry.userEdited = true
            if !entry.eventIdentifier.isEmpty, hasAccess(),
               let ev = sharedStore.event(withIdentifier: entry.eventIdentifier) {
                ev.title = entry.title
                if let notes = ev.notes {
                    ev.notes = notes.replacingOccurrences(of: "科目：\(oc)", with: "科目：\(nc)")
                }
                try? sharedStore.save(ev, span: .thisEvent, commit: true)
            }
            prefs.syncMap[k] = entry
            count += 1
        }
        return count
    }

    static func wipeAll(prefs: inout AppPreferences) async -> Int {
        var removed = 0
        if hasAccess() {
            for (_, entry) in prefs.syncMap where !entry.eventIdentifier.isEmpty {
                if let ev = sharedStore.event(withIdentifier: entry.eventIdentifier) {
                    if let _ = try? sharedStore.remove(ev, span: .thisEvent, commit: false) {
                        removed += 1
                    }
                }
            }
            try? sharedStore.commit()
        }
        prefs.syncMap.removeAll()
        await ReminderManager.forgetAll(prefs: &prefs)
        return removed
    }

    private static func applyAlarms(to event: EKEvent, days: [Int]) {
        event.alarms = days.map { EKAlarm(relativeOffset: -Double($0) * 86_400) }
    }
}
