import Foundation

struct Course: Codable, Hashable {
    var courseId: String = ""
    var classId: String = ""
    var cpi: String = ""
    var personId: String = ""
    var name: String = ""
    var teacher: String = ""
    var cover: String = ""
    var enc: String = ""
    var workEnc: String = ""
    var openc: String = ""
}

struct Assignment: Codable, Hashable {
    var workId: String = ""
    var courseId: String = ""
    var classId: String = ""
    var personId: String = ""
    var courseName: String = ""
    var cover: String = ""
    var name: String = ""
    var status: String = ""
    var startMs: Int64 = 0
    var deadlineMs: Int64 = 0
    var url: String = ""
    var detail: String = ""
    var summary: String = ""

    var titlePart: String {
        let trimmed = Parse.oneLine(name)
        return trimmed.isEmpty ? "作业" : trimmed
    }

    var isSubmittedOnChaoxing: Bool {
        let s = Parse.oneLine(status)
        if s.isEmpty { return false }
        let undo = ["未交", "未提交", "重做", "打回", "未完成"]
        if undo.contains(where: { s.contains($0) }) { return false }
        let markers = ["已交", "已提交", "已完成", "待批阅", "已批阅",
                       "待批改", "已批改", "待互评", "互评中", "已评", "合格", "通过", "已得分", "分数"]
        if markers.contains(where: { s.contains($0) }) { return true }
        return Parse.regexMatchesExact(s, pattern: "^\\d+(?:\\.\\d+)?\\s*分?$")
    }

    var isExpiredOnChaoxing: Bool {
        let s = Parse.oneLine(status)
        return ["已过期", "已截止", "已结束"].contains { s.contains($0) }
    }

    var isCompletedOnChaoxing: Bool {
        isSubmittedOnChaoxing || isExpiredOnChaoxing
    }
}

struct SyncEntry: Codable, Identifiable, Hashable {
    var id: String { key }
    var key: String
    var workId: String = ""
    var courseId: String = ""
    var eventIdentifier: String = ""
    var deadlineMs: Int64 = 0
    var title: String = ""       // 科目-MM/dd-HH:mm
    var name: String = ""        // 原始作业名
    var course: String = ""
    var status: String = ""
    var cover: String = ""
    var userEdited: Bool = false
    var plannedMs: Int64 = 0
    var detail: String = ""
    var summary: String = ""
    var url: String = ""
    var note: String = ""
    var isManual: Bool { key.hasPrefix("manual:") }

    var effectiveDisplayName: String {
        let trimmedName = Parse.oneLine(name)
        if !trimmedName.isEmpty { return trimmedName }
        return title
    }
}

struct NagRecord: Codable, Hashable {
    var key: String
    var course: String
    var name: String
    var deadlineMs: Int64
    var lines: [String]
    var mode: String = "nag" // "nag" or "plan"
}

struct HistoryRecord: Codable, Identifiable, Hashable {
    var id: String { "\(key)_\(doneAtMs)" }
    var key: String
    var title: String
    var course: String
    var deadlineMs: Int64
    var doneAtMs: Int64
    var earlyMs: Int64
    var independent: Bool
    var related: Bool
    var imagePath: String
    var message: String
}

struct StatsSummary: Hashable {
    var grade: String = "D"
    var score: Double = 0
    var totalCount: Int = 0
    var independentCount: Int = 0
    var avgEarlyHours: Double = 0
    var streakDays: Int = 0
}

struct SyncResult: Hashable {
    var foundCount: Int = 0
    var createdCount: Int = 0
    var updatedCount: Int = 0
    var autoCompletedCount: Int = 0
    var failedCount: Int = 0
    var message: String = ""
    var riskBlocked: Bool = false
    var needsLogin: Bool = false
}

struct CachedDetail: Codable {
    var startMs: Int64 = 0
    var deadlineMs: Int64 = 0
    var updatedMs: Int64 = 0
    var detail: String = ""
    var summary: String = ""
}

struct AppPreferences: Codable {
    var cookie: String = ""
    var userName: String = ""
    var userAvatar: String = ""
    var lastSyncAtMs: Int64 = 0
    var lastStatus: String = "尚未同步"
    var calendarIdentifier: String = ""
    var calendarTitle: String = ""
    var remindDays: [Int] = [1, 2, 3, 5]
    var fetchDetail: Bool = true
    var writeCalendar: Bool = true
    var gentleMode: Bool = true
    var llmEnabled: Bool = true
    var llmBase: String = "https://api.deepseek.com"
    var llmModel: String = "deepseek-chat"
    var customLlmKey: String = ""
    var courseMap: [String: String] = [:]
    var itemCache: [String: CachedDetail] = [:]
    var syncMap: [String: SyncEntry] = [:]
    var nagMap: [String: NagRecord] = [:]
    var history: [HistoryRecord] = []
    var widgetCheer: String = ""

    var effectiveLlmKey: String {
        let custom = customLlmKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.count >= 8 ? custom : Secrets.llmKey()
    }

    var isLoggedIn: Bool {
        cookie.contains("_uid=")
    }

    var sortedRemindDays: [Int] {
        let clean = Set(remindDays.filter { $0 >= 0 && $0 <= 30 })
        return clean.isEmpty ? [1, 2, 3, 5] : clean.sorted()
    }
}
