import SwiftUI

/// Animated vector notebook mascot with blinking eyes, gentle bob, and golden sparkle.
struct MascotView: View {
    var size: CGFloat = 56
    @State private var floatUp = false
    @State private var blink = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.96), Color(hex: 0xF3E9FF).opacity(0.92)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        HStack(spacing: 0) {
                            LinearGradient(
                                colors: [Theme.primaryPurple, Theme.blossomPink],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(width: size * 0.2)
                            Spacer(minLength: 0)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                            .strokeBorder(.white.opacity(0.85), lineWidth: 1.5)
                    )
                    .shadow(color: Theme.primaryPurple.opacity(0.28), radius: 8, y: 4)

                // Face (shifted slightly right of spine)
                VStack(spacing: size * 0.08) {
                    HStack(spacing: size * 0.16) {
                        eyeView
                        eyeView
                    }
                    // Smile arc
                    SmileShape()
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: max(1.8, size * 0.045), lineCap: .round))
                        .frame(width: size * 0.22, height: size * 0.1)
                }
                .offset(x: size * 0.09, y: size * 0.04)

                // Rosy cheeks
                HStack(spacing: size * 0.28) {
                    Capsule()
                        .fill(Theme.blossomPink.opacity(0.5))
                        .frame(width: size * 0.12, height: size * 0.065)
                    Capsule()
                        .fill(Theme.blossomPink.opacity(0.5))
                        .frame(width: size * 0.12, height: size * 0.065)
                }
                .offset(x: size * 0.09, y: size * 0.08)
            }
            .frame(width: size, height: size * 1.02)

            // Sparkle star
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.26, weight: .bold))
                .foregroundStyle(Color(hex: 0xFFD64F))
                .shadow(color: .orange.opacity(0.45), radius: 3)
                .offset(x: size * 0.1, y: -size * 0.1)
        }
        .offset(y: floatUp ? -3 : 2)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                floatUp = true
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 2.6...4.8)))
                blink = true
                try? await Task.sleep(for: .milliseconds(130))
                blink = false
            }
        }
    }

    private var eyeView: some View {
        Capsule()
            .fill(Theme.ink)
            .frame(width: size * 0.095, height: blink ? max(2, size * 0.025) : size * 0.125)
            .animation(.easeInOut(duration: 0.1), value: blink)
    }
}

private struct SmileShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.2))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.2),
            control: CGPoint(x: rect.midX, y: rect.maxY * 1.15)
        )
        return p
    }
}
