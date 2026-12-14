import Foundation

final class LogStore {
    static let shared = LogStore()

    private let lock = NSLock()
    private var entries: [String] = []
    private let maxEntries = 600
    private let formatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "HH:mm:ss.SSS"
        return df
    }()

    private init() {}

    func i(_ msg: String) { append("I", msg) }
    func w(_ msg: String) { append("W", msg) }
    func e(_ msg: String) { append("E", msg) }

    func raw(_ tag: String, _ body: String) {
        let preview = body.count > 260 ? String(body.prefix(260)) + "…" : body
        append("R", "[\(tag)] len=\(body.count) \(Parse.oneLine(preview))")
    }

    private func append(_ level: String, _ msg: String) {
        let line = "\(formatter.string(from: Date())) [\(level)] \(msg)"
        lock.lock()
        entries.append(line)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        lock.unlock()
    }

    func snapshotLines() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    func dumpText() -> String {
        snapshotLines().joined(separator: "\n")
    }

    func clear() {
        lock.lock()
        entries.removeAll()
        lock.unlock()
    }
}
