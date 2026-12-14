import Foundation
import UserNotifications

enum ReminderManager {
    private static let idPrefix = "cxhw_nag_"
    private static let maxBudget = 56 // Leave headroom under iOS's 64 pending notification limit

    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            LogStore.shared.w("notification auth failed: \(error.localizedDescription)")
            return false
        }
    }

    static func watchNag(prefs: inout AppPreferences, key: String, course: String, name: String, deadlineMs: Int64) async {
        _ = await requestAuthorization()
        let lines = await Summarizer.nagLines(prefs, course: course, name: name, deadlineMs: deadlineMs)
        let rec = NagRecord(key: key, course: course, name: name, deadlineMs: deadlineMs, lines: lines, mode: "nag")
        prefs.nagMap[key] = rec
        await rescheduleAll(prefs: &prefs)
    }

    static func schedulePlan(prefs: inout AppPreferences, key: String, course: String, name: String, planMs: Int64) async {
        _ = await requestAuthorization()
        let rec = NagRecord(
            key: key,
            course: course,
            name: name,
            deadlineMs: planMs,
            lines: ["⏱ 到你自己定的写完时间了：现在开始写，别再刷手机。"],
            mode: "plan"
        )
        prefs.nagMap[key] = rec
        await rescheduleAll(prefs: &prefs)
    }

    static func forget(prefs: inout AppPreferences, key: String) async {
        prefs.nagMap.removeValue(forKey: key)
        await rescheduleAll(prefs: &prefs)
    }

    static func forgetAll(prefs: inout AppPreferences) async {
        prefs.nagMap.removeAll()
        await removeAllCxhwNotifications()
    }

    static func rescheduleAll(prefs: inout AppPreferences) async {
        await removeAllCxhwNotifications()
        let now = Parse.nowMs()
        var valid: [NagRecord] = []
        for (k, rec) in prefs.nagMap {
            if rec.deadlineMs <= now + 60_000 {
                prefs.nagMap.removeValue(forKey: k)
            } else {
                valid.append(rec)
            }
        }
        guard !valid.isEmpty else { return }

        // Sort soonest deadlines first so urgent items receive full checkpoints
        valid.sort { $0.deadlineMs < $1.deadlineMs }
        let perItemCap = max(4, maxBudget / valid.count)
        let center = UNUserNotificationCenter.current()
        var totalScheduled = 0

        for rec in valid {
            guard totalScheduled < maxBudget else { break }
            if rec.mode == "plan" {
                let fireDate = Date(timeIntervalSince1970: Double(rec.deadlineMs) / 1000.0)
                if fireDate > Date() {
                    let body = rec.lines.first ?? "⏱ 到你自己定的写完时间了：现在开始写，别再刷手机。"
                    await enqueue(
                        center: center,
                        id: "\(idPrefix)plan_\(safeId(rec.key))",
                        title: rec.course.isEmpty ? rec.name : "\(rec.course) · \(rec.name)",
                        body: body,
                        fireDate: fireDate
                    )
                    totalScheduled += 1
                }
                continue
            }

            // Escalating offsets before deadline (seconds): from 8h down to deadline
            let offsetsSec: [Int64] = [
                28_800, 21_600, 14_400, 10_800, 7_200, 5_400,
                3_600, 2_700, 1_800, 1_200, 900, 600, 300, 120, 0
            ]
            var scheduledForItem = 0
            for (idx, offset) in offsetsSec.reversed().enumerated() {
                guard totalScheduled < maxBudget, scheduledForItem < perItemCap else { break }
                let fireMs = rec.deadlineMs - offset * 1000
                guard fireMs > now + 5_000 else { continue }
                let body = pickNagBody(lines: rec.lines, remainSec: offset)
                let titleCourse = rec.course.isEmpty ? "作业催命" : rec.course
                let id = "\(idPrefix)n_\(safeId(rec.key))_\(idx)"
                await enqueue(
                    center: center,
                    id: id,
                    title: "\(titleCourse) · \(rec.name)",
                    body: body,
                    fireDate: Date(timeIntervalSince1970: Double(fireMs) / 1000.0)
                )
                scheduledForItem += 1
                totalScheduled += 1
            }
        }
        LogStore.shared.i("notifications scheduled: \(totalScheduled) across \(valid.count) items")
    }

    private static func pickNagBody(lines: [String], remainSec: Int64) -> String {
        if remainSec <= 0 {
            return "🚨 已经到截止时间了！快检查提交！"
        }
        let pool = lines.isEmpty ? Summarizer.nagFallback : lines
        let stage: Int
        switch remainSec {
        case ..<300: stage = 5
        case ..<900: stage = 4
        case ..<1800: stage = 3
        case ..<3600: stage = 2
        case ..<10800: stage = 1
        default: stage = 0
        }
        let idx = min(pool.count - 1, stage * 2)
        let leftText: String
        if remainSec >= 3600 {
            leftText = "\(remainSec / 3600) 小时"
        } else if remainSec >= 60 {
            leftText = "\(remainSec / 60) 分钟"
        } else {
            leftText = "\(remainSec) 秒"
        }
        return pool[max(0, idx)].replacingOccurrences(of: "{left}", with: leftText)
    }

    private static func enqueue(center: UNUserNotificationCenter, id: String, title: String, body: String, fireDate: Date) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        do {
            try await center.add(request)
        } catch {
            LogStore.shared.w("schedule notification failed: \(error.localizedDescription)")
        }
    }

    private static func removeAllCxhwNotifications() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let ids = pending.map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        if !ids.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    private static func safeId(_ s: String) -> String {
        let hash = abs(s.hashValue)
        return String(hash)
    }
}
