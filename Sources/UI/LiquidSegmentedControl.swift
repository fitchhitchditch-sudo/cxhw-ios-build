import SwiftUI

enum DashboardTab: Int, CaseIterable, Identifiable {
    case byDate = 0
    case byCourse = 1
    case calendar = 2

    var id: Int { rawValue }

    var emoji: String {
        switch self {
        case .byDate: return "📅"
        case .byCourse: return "📚"
        case .calendar: return "🗓"
        }
    }

    var title: String {
        switch self {
        case .byDate: return "按日期"
        case .byCourse: return "按课程"
        case .calendar: return "日历"
        }
    }
}

/// Interactive iOS 26 Liquid Glass segmented control:
/// - Translucent refractive glass orb while dragging with rubber-band edges & 1.07x lift
/// - Settles with spring physics into vibrant purple-pink tinted Liquid Glass at rest
/// - Triggers crisp single Taptic Engine tick per tab boundary crossed
struct LiquidSegmentedControl: View {
    @Binding var selection: DashboardTab

    @Namespace private var glassNS
    @State private var isDragging = false
    @State private var dragTranslation: CGFloat = 0
    @State private var dragStartIndex: Int = 0
    @State private var hoveredIndex: Int = 0
    @State private var hapticCount: Int = 0

    private let tabs = DashboardTab.allCases

    var body: some View {
        GeometryReader { geo in
            let horizontalPad: CGFloat = 5
            let usableWidth = max(1, geo.size.width - horizontalPad * 2)
            let segmentWidth = usableWidth / CGFloat(tabs.count)
            let restingX = CGFloat(selection.rawValue) * segmentWidth
            let activeX = isDragging
                ? rubberBandedOffset(resting: CGFloat(dragStartIndex) * segmentWidth + dragTranslation, maxOffset: usableWidth - segmentWidth)
                : restingX
            let visualIndex = isDragging ? hoveredIndex : selection.rawValue

            GlassEffectContainer(spacing: 14) {
                ZStack(alignment: .leading) {
                    // Outer refractive track
                    Capsule()
                        .fill(.clear)
                        .glassEffect(.regular, in: .capsule)

                    // Sliding Liquid Glass thumb: clear refractive lens while dragging, tinted accent pill at rest
                    Capsule()
                        .fill(isDragging ? AnyShapeStyle(Color.white.opacity(0.14)) : AnyShapeStyle(Theme.heroGradient))
                        .frame(width: segmentWidth, height: max(20, geo.size.height - 10))
                        .glassEffect(
                            isDragging
                                ? .regular.interactive()
                                : .regular.tint(Theme.primaryPurple.opacity(0.32)).interactive(),
                            in: .capsule
                        )
                        .glassEffectID("segmentThumb", in: glassNS)
                        .scaleEffect(isDragging ? 1.07 : 1.0)
                        .shadow(
                            color: isDragging ? .black.opacity(0.14) : Theme.primaryPurple.opacity(0.28),
                            radius: isDragging ? 10 : 6,
                            y: isDragging ? 4 : 2
                        )
                        .offset(x: horizontalPad + activeX)

                    // Labels row
                    HStack(spacing: 0) {
                        ForEach(tabs) { tab in
                            let selected = visualIndex == tab.rawValue
                            let activeColor: Color = (selected && !isDragging) ? .white : Theme.ink
                            HStack(spacing: 5) {
                                Text(tab.emoji)
                                    .font(.system(size: 14))
                                Text(tab.title)
                                    .font(.system(size: 14, weight: selected ? .semibold : .medium, design: .rounded))
                            }
                            .foregroundStyle(activeColor)
                            .frame(width: segmentWidth, height: geo.size.height)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                guard selection != tab else { return }
                                hapticCount += 1
                                withAnimation(.spring(duration: 0.42, bounce: 0.28)) {
                                    selection = tab
                                    hoveredIndex = tab.rawValue
                                }
                            }
                        }
                    }
                    .padding(.horizontal, horizontalPad)
                }
                .contentShape(Capsule())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { value in
                            if !isDragging {
                                withAnimation(.spring(duration: 0.22, bounce: 0.25)) {
                                    isDragging = true
                                }
                                dragStartIndex = selection.rawValue
                                hoveredIndex = selection.rawValue
                            }
                            dragTranslation = value.translation.width
                            let centerX = CGFloat(dragStartIndex) * segmentWidth + dragTranslation + segmentWidth * 0.5
                            let clamped = min(max(Int(floor(centerX / segmentWidth)), 0), tabs.count - 1)
                            if clamped != hoveredIndex {
                                hoveredIndex = clamped
                                hapticCount += 1
                            }
                        }
                        .onEnded { value in
                            let centerX = CGFloat(dragStartIndex) * segmentWidth + value.predictedEndTranslation.width * 0.45 + dragTranslation * 0.55 + segmentWidth * 0.5
                            let target = min(max(Int(floor(centerX / segmentWidth)), 0), tabs.count - 1)
                            if let tab = DashboardTab(rawValue: target) {
                                if target != hoveredIndex {
                                    hapticCount += 1
                                }
                                withAnimation(.spring(duration: 0.46, bounce: 0.3)) {
                                    selection = tab
                                    hoveredIndex = target
                                    isDragging = false
                                    dragTranslation = 0
                                }
                            } else {
                                withAnimation(.spring(duration: 0.42, bounce: 0.28)) {
                                    isDragging = false
                                    dragTranslation = 0
                                }
                            }
                        }
                )
            }
        }
        .frame(height: 50)
        .sensoryFeedback(.selection, trigger: hapticCount)
        .onChange(of: selection) { _, newValue in
            hoveredIndex = newValue.rawValue
        }
    }

    private func rubberBandedOffset(resting: CGFloat, maxOffset: CGFloat) -> CGFloat {
        if resting < 0 {
            return resting * 0.22
        } else if resting > maxOffset {
            return maxOffset + (resting - maxOffset) * 0.22
        }
        return resting
    }
}
