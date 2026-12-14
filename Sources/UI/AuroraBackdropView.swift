import SwiftUI

/// Gemini-style fluid animated MeshGradient aurora running at native ProMotion 120Hz.
struct AuroraBackdropView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            staticBackdrop
        } else {
            TimelineView(.animation(minimumInterval: nil, paused: false)) { context in
                let t = context.date.timeIntervalSinceReferenceDate * 0.42
                mesh(at: t)
            }
            .ignoresSafeArea()
        }
    }

    private var staticBackdrop: some View {
        mesh(at: 0)
            .ignoresSafeArea()
    }

    private func mesh(at t: Double) -> some View {
        let dx1 = Float(0.5 + 0.14 * sin(t * 0.85))
        let dy1 = Float(0.45 + 0.12 * cos(t * 0.68))
        let dx2 = Float(0.18 + 0.08 * cos(t * 0.55))
        let dy2 = Float(0.75 + 0.09 * sin(t * 0.72))
        let dx3 = Float(0.84 + 0.09 * sin(t * 0.62))
        let dy3 = Float(0.22 + 0.08 * cos(t * 0.79))

        return MeshGradient(
            width: 3,
            height: 3,
            points: [
                SIMD2(0.0, 0.0), SIMD2(dx3 * 0.6, 0.0), SIMD2(1.0, 0.0),
                SIMD2(0.0, dy2 * 0.6), SIMD2(dx1, dy1), SIMD2(1.0, dy3 * 1.4),
                SIMD2(0.0, 1.0), SIMD2(dx2 * 1.8, 1.0), SIMD2(1.0, 1.0)
            ],
            colors: [
                Color(hex: 0xEDE7FF), Color(hex: 0xF5ECFF), Color(hex: 0xFFE6F3),
                Color(hex: 0xE6ECFF), Color(hex: 0xF9E9FA), Color(hex: 0xFFE3EE),
                Color(hex: 0xEDE8FF), Color(hex: 0xFCE8F6), Color(hex: 0xE8F0FF)
            ],
            smoothsColors: true
        )
        .overlay(
            RadialGradient(
                colors: [
                    Color(hex: 0xB98BFF).opacity(0.24),
                    Color(hex: 0xFF7FB0).opacity(0.14),
                    .clear
                ],
                center: UnitPoint(x: Double(dx1), y: Double(dy1) * 0.65),
                startRadius: 20,
                endRadius: 360
            )
            .ignoresSafeArea()
        )
    }
}
