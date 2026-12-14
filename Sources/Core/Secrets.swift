import Foundation

enum Secrets {
    private static let mask: [UInt8] = Array("cxhw#2026$lzu@helper".utf8)
    private static let d: [UInt8] = []

    static func llmKey() -> String {
        guard !d.isEmpty else { return "" }
        var raw = [UInt8](repeating: 0, count: d.count)
        for i in 0..<d.count {
            let mix = UInt8((i * 37 + 11) & 0xFF)
            raw[i] = d[i] ^ mask[i % mask.count] ^ mix
        }
        return String(bytes: raw, encoding: .utf8) ?? ""
    }
}
