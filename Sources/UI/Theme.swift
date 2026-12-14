import SwiftUI

enum Theme {
    // Vibrant purple-pink palette matching the Android signature look
    static let primaryPurple = Color(hex: 0x7C6CF8)
    static let softLavender = Color(hex: 0xB98BFF)
    static let blossomPink = Color(hex: 0xFF7FB0)
    static let heroGradient = LinearGradient(
        colors: [
            Color(hex: 0x8F7BFF),
            Color(hex: 0xC68CFF),
            Color(hex: 0xFF88B9)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let ink = Color(hex: 0x1F1838)
    static let inkSecondary = Color(hex: 0x5E567C)
    static let inkMuted = Color(hex: 0x8A81A8)

    static let urgentRed = Color(hex: 0xF43F5E)
    static let soonAmber = Color(hex: 0xF59E0B)
    static let calmPurple = Color(hex: 0x7C6CF8)
    static let successGreen = Color(hex: 0x10B981)

    static func urgencyColor(for deadlineMs: Int64) -> Color {
        guard deadlineMs > 0 else { return calmPurple }
        let hours = Double(deadlineMs - Parse.nowMs()) / 3_600_000.0
        if hours <= 24 { return urgentRed }
        if hours <= 72 { return soonAmber }
        return calmPurple
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}
