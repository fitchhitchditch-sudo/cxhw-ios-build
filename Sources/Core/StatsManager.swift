import Foundation
import UIKit

enum StatsManager {
    private static let msPerDay: Int64 = 86_400_000

    static func hasKey(_ prefs: AppPreferences, key: String) -> Bool {
        prefs.history.contains { $0.key == key }
    }

    static func record(
        prefs: inout AppPreferences,
        key: String,
        title: String,
        course: String,
        deadlineMs: Int64,
        independent: Bool,
        related: Bool,
        imagePath: String,
        message: String
    ) {
        let now = Parse.nowMs()
        let early: Int64 = deadlineMs > 0 ? (deadlineMs - now) : 0
        let rec = HistoryRecord(
            key: key,
            title: title,
            course: course,
            deadlineMs: deadlineMs,
            doneAtMs: now,
            earlyMs: early,
            independent: independent,
            related: related,
            imagePath: imagePath,
            message: message
        )
        prefs.history.insert(rec, at: 0)
        if prefs.history.count > 200 {
            prefs.history = Array(prefs.history.prefix(200))
        }
        LogStore.shared.i("stats record: key=\(key) ok=\(independent && related) earlyMin=\(early / 60000)")
    }

    static func summary(from history: [HistoryRecord]) -> StatsSummary {
        var s = StatsSummary()
        var earlySum: Int64 = 0
        var earlyCount: Int = 0
        for r in history {
            s.totalCount += 1
            if r.independent && r.related {
                s.independentCount += 1
            }
            if r.earlyMs > 0 {
                earlySum += r.earlyMs
                earlyCount += 1
            }
        }
        if earlyCount > 0 {
            s.avgEarlyHours = Double(earlySum) / Double(earlyCount) / 3_600_000.0
        }
        s.streakDays = earlyStreak(from: history)
        s.score = Double(s.totalCount) * 8.0 + min(48.0, s.avgEarlyHours) * 3.0 + Double(s.streakDays) * 4.0
        if s.score >= 160 {
            s.grade = "A"
        } else if s.score >= 90 {
            s.grade = "B"
        } else if s.score >= 40 {
            s.grade = "C"
        } else {
            s.grade = "D"
        }
        return s
    }

    static func earlyStreak(from history: [HistoryRecord]) -> Int {
        var n = 0
        for r in history {
            guard r.related else { continue }
            if r.earlyMs > 0 {
                n += 1
            } else {
                break
            }
        }
        return n
    }

    static func contextPrompt(prefs: AppPreferences) -> String {
        let s = summary(from: prefs.history)
        return "累计按时写完 \(s.totalCount) 次（独立 \(s.independentCount) 次），连续提前 \(s.streakDays) 次，平均提前 \(String(format: "%.1f", s.avgEarlyHours)) 小时，评级 \(s.grade)"
    }

    static func localCheer(prefs: AppPreferences, nearestDeadlineMs: Int64) -> String {
        let s = summary(from: prefs.history)
        if nearestDeadlineMs > 0 {
            let leftHours = (nearestDeadlineMs - Parse.nowMs()) / 3_600_000
            if leftHours <= 2 {
                return "🔥 马上截稿，别看手机，先写这条！"
            } else if leftHours <= 12 {
                return "⏳ 离截止不到 \(max(1, leftHours)) 小时，趁早收工！"
            }
        }
        if s.streakDays >= 3 {
            return "✨ 已连续提前 \(s.streakDays) 次，保持住 \(s.grade) 级节奏！"
        }
        return "💜 打开看一眼，早写完早轻松～"
    }

    static func saveProofImage(_ image: UIImage) -> String {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return ""
        }
        let dir = docs.appendingPathComponent("proof", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let resized = resizeIfNeeded(image, maxDimension: 1400)
        guard let data = resized.jpegData(compressionQuality: 0.84) else { return "" }
        let file = dir.appendingPathComponent("proof_\(Parse.nowMs())_\(UUID().uuidString.prefix(6)).jpg")
        do {
            try data.write(to: file)
            return file.lastPathComponent
        } catch {
            LogStore.shared.w("saveProofImage failed: \(error.localizedDescription)")
            return ""
        }
    }

    static func loadProofImage(fileNameOrPath: String) -> UIImage? {
        guard !fileNameOrPath.isEmpty else { return nil }
        if FileManager.default.fileExists(atPath: fileNameOrPath), let img = UIImage(contentsOfFile: fileNameOrPath) {
            return img
        }
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let file = docs.appendingPathComponent("proof", isDirectory: true).appendingPathComponent((fileNameOrPath as NSString).lastPathComponent)
        return UIImage(contentsOfFile: file.path)
    }

    private static func resizeIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let maxSide = max(size.width, size.height)
        guard maxSide > maxDimension else { return image }
        let scale = maxDimension / maxSide
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
