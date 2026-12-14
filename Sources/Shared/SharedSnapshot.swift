import Foundation

public struct WidgetAssignmentItem: Codable, Identifiable, Hashable {
    public var id: String { key }
    public let key: String
    public let course: String
    public let title: String
    public let deadlineMs: Int64
    public let plannedMs: Int64
    public let status: String

    public init(
        key: String,
        course: String,
        title: String,
        deadlineMs: Int64,
        plannedMs: Int64,
        status: String
    ) {
        self.key = key
        self.course = course
        self.title = title
        self.deadlineMs = deadlineMs
        self.plannedMs = plannedMs
        self.status = status
    }
}

public struct WidgetSnapshot: Codable {
    public var items: [WidgetAssignmentItem]
    public var totalCount: Int
    public var streakDays: Int
    public var grade: String
    public var cheer: String
    public var updatedMs: Int64

    public init(
        items: [WidgetAssignmentItem] = [],
        totalCount: Int = 0,
        streakDays: Int = 0,
        grade: String = "D",
        cheer: String = "打开学习通作业助手同步一下～",
        updatedMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.items = items
        self.totalCount = totalCount
        self.streakDays = streakDays
        self.grade = grade
        self.cheer = cheer
        self.updatedMs = updatedMs
    }
}

public enum SharedStorage {
    public static let appGroupId = "group.com.lzu.cxhw"
    private static let snapshotKey = "widget_snapshot_v1"

    public static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupId) ?? .standard
    }

    public static func saveSnapshot(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
    }

    public static func loadSnapshot() -> WidgetSnapshot {
        guard let data = defaults.data(forKey: snapshotKey),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return WidgetSnapshot()
        }
        return snap
    }
}
