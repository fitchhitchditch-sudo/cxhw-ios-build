import Foundation
import Observation
import UIKit

@Observable
@MainActor
final class AppStore {
    static let shared = AppStore()

    var prefs: AppPreferences = AppPreferences()
    var isSyncing: Bool = false
    var syncProgressText: String = ""
    var syncProgressPercent: Int = 0
    var showAntispiderButton: Bool = false
    var toastMessage: String?

    private static let storageKey = "cxhw_prefs_v1"

    private init() {
        load()
        SyncEngine.pushWidgetSnapshot(prefs: prefs)
    }

    var sortedAssignments: [SyncEntry] {
        prefs.syncMap.values.sorted { a, b in
            let da = a.deadlineMs > 0 ? a.deadlineMs : Int64.max
            let db = b.deadlineMs > 0 ? b.deadlineMs : Int64.max
            if da != db { return da < db }
            return a.title < b.title
        }
    }

    var groupedByCourse: [(course: String, cover: String, items: [SyncEntry])] {
        let groups = Dictionary(grouping: sortedAssignments) { item in
            item.course.isEmpty ? "学习通" : item.course
        }
        return groups.map { course, list in
            let sorted = list.sorted { a, b in
                (a.deadlineMs > 0 ? a.deadlineMs : Int64.max) < (b.deadlineMs > 0 ? b.deadlineMs : Int64.max)
            }
            let cover = sorted.first(where: { !$0.cover.isEmpty })?.cover ?? ""
            return (course: course, cover: cover, items: sorted)
        }
        .sorted { lhs, rhs in
            let ldl = lhs.items.first?.deadlineMs ?? Int64.max
            let rdl = rhs.items.first?.deadlineMs ?? Int64.max
            return ldl < rdl
        }
    }

    var stats: StatsSummary {
        StatsManager.summary(from: prefs.history)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(prefs) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode(AppPreferences.self, from: data) else {
            return
        }
        prefs = decoded
    }

    func applyLoginCookie(_ rawCookie: String) async {
        let clean = ChaoxingHTTP.cleanCookie(rawCookie)
        prefs.cookie = clean
        prefs.lastStatus = "已登录学习通，点「立即同步」拉取作业"
        showAntispiderButton = false
        save()
        LogStore.shared.i("cookie updated len=\(clean.count)")
    }

    func logout() async {
        prefs.cookie = ""
        prefs.userName = ""
        prefs.userAvatar = ""
        prefs.lastStatus = "已退出学习通登录"
        showAntispiderButton = false
        save()
    }

    func syncNow() async {
        guard !isSyncing else { return }
        guard prefs.isLoggedIn else {
            toastMessage = "请先登录学习通"
            return
        }
        isSyncing = true
        syncProgressPercent = 4
        syncProgressText = "准备连接学习通…"
        var working = prefs
        let res = await SyncEngine.run(prefs: &working) { text, pct in
            await MainActor.run {
                self.syncProgressText = text
                self.syncProgressPercent = pct
            }
        }
        prefs = working
        showAntispiderButton = res.riskBlocked
        isSyncing = false
        syncProgressText = ""
        syncProgressPercent = 0
        save()
        await ReminderManager.rescheduleAll(prefs: &working)
        prefs = working
        save()
        toastMessage = res.message
    }

    func isNagging(key: String) -> Bool {
        if let rec = prefs.nagMap[key] {
            return rec.mode == "nag"
        }
        return false
    }

    func toggleNag(for entry: SyncEntry) async {
        var working = prefs
        if isNagging(key: entry.key) {
            await ReminderManager.forget(prefs: &working, key: entry.key)
            prefs = working
            save()
            toastMessage = "已取消狂催：\(entry.effectiveDisplayName)"
        } else {
            guard entry.deadlineMs > Parse.nowMs() else {
                toastMessage = "这条作业已经过截止时间啦"
                return
            }
            toastMessage = "正在生成渐变催命文案…"
            await ReminderManager.watchNag(
                prefs: &working,
                key: entry.key,
                course: entry.course,
                name: entry.effectiveDisplayName,
                deadlineMs: entry.deadlineMs
            )
            prefs = working
            save()
            toastMessage = "已开启到点狂催（截止前 8 小时渐变提醒）"
        }
    }

    func setPlanned(key: String, planMs: Int64) async -> Bool {
        var working = prefs
        let ok = await CalendarSyncer.setPlanned(prefs: &working, key: key, planMs: planMs)
        prefs = working
        save()
        SyncEngine.pushWidgetSnapshot(prefs: prefs)
        return ok
    }

    func updateAssignment(key: String, course: String, name: String, deadlineMs: Int64, note: String) async {
        var working = prefs
        await CalendarSyncer.updateEntry(prefs: &working, key: key, course: course, name: name, deadlineMs: deadlineMs, note: note)
        prefs = working
        save()
        SyncEngine.pushWidgetSnapshot(prefs: prefs)
        toastMessage = "已更新日程"
    }

    func addManualAssignment(course: String, name: String, deadlineMs: Int64, note: String) async {
        var working = prefs
        _ = await CalendarSyncer.createManual(prefs: &working, course: course, name: name, deadlineMs: deadlineMs, note: note)
        prefs = working
        save()
        SyncEngine.pushWidgetSnapshot(prefs: prefs)
        toastMessage = "已写入日程与待办"
    }

    func deleteAssignment(key: String) async {
        var working = prefs
        await CalendarSyncer.deleteOne(prefs: &working, key: key)
        prefs = working
        save()
        SyncEngine.pushWidgetSnapshot(prefs: prefs)
        toastMessage = "已从待办和系统日历删除"
    }

    func renameCourse(oldName: String, newName: String) {
        var working = prefs
        let n = CalendarSyncer.renameCourse(prefs: &working, oldCourse: oldName, newCourse: newName)
        prefs = working
        save()
        SyncEngine.pushWidgetSnapshot(prefs: prefs)
        toastMessage = n > 0 ? "已把 \(n) 条作业重命名为「\(newName)」" : "没有需要更新的条目"
    }

    func wipeCalendar() async {
        var working = prefs
        let n = await CalendarSyncer.wipeAll(prefs: &working)
        prefs = working
        save()
        SyncEngine.pushWidgetSnapshot(prefs: prefs)
        toastMessage = "已清空 \(n) 条学习通日历事件与待办"
    }

    func completeWithProof(
        entry: SyncEntry,
        honest: Bool,
        image: UIImage?
    ) async -> String {
        var working = prefs
        let early = entry.deadlineMs > 0 ? max(0, entry.deadlineMs - Parse.nowMs()) : 0
        let feedback = honest
            ? await Summarizer.proofPraise(working, name: entry.effectiveDisplayName, earlyMs: early)
            : await Summarizer.proofScoldCheat(working, name: entry.effectiveDisplayName)
        let savedPath = image.map { StatsManager.saveProofImage($0) } ?? ""
        StatsManager.record(
            prefs: &working,
            key: entry.key,
            title: entry.effectiveDisplayName,
            course: entry.course,
            deadlineMs: entry.deadlineMs,
            independent: honest,
            related: true,
            imagePath: savedPath,
            message: feedback
        )
        await CalendarSyncer.markDone(prefs: &working, key: entry.key)
        prefs = working
        save()
        SyncEngine.pushWidgetSnapshot(prefs: prefs)
        return feedback
    }

    func rescheduleRemindersOnForeground() async {
        var working = prefs
        await ReminderManager.rescheduleAll(prefs: &working)
        prefs = working
        save()
    }
}
