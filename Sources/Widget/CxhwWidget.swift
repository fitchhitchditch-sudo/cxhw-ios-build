import SwiftUI
import WidgetKit

struct CxhwWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct CxhwWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> CxhwWidgetEntry {
        CxhwWidgetEntry(
            date: Date(),
            snapshot: WidgetSnapshot(
                items: [
                    WidgetAssignmentItem(
                        key: "sample1",
                        course: "高等数学（同济版）",
                        title: "第三章微分中值定理作业",
                        deadlineMs: Int64(Date().addingTimeInterval(6 * 3600).timeIntervalSince1970 * 1000),
                        plannedMs: 0,
                        status: "未交"
                    )
                ],
                totalCount: 3,
                streakDays: 4,
                grade: "B",
                cheer: "✨ 趁早写完两道大题，今晚早点睡～"
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (CxhwWidgetEntry) -> Void) {
        completion(CxhwWidgetEntry(date: Date(), snapshot: SharedStorage.loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CxhwWidgetEntry>) -> Void) {
        let entry = CxhwWidgetEntry(date: Date(), snapshot: SharedStorage.loadSnapshot())
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct CxhwWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CxhwWidgetEntry

    var body: some View {
        Group {
            if family == .systemSmall {
                smallLayout
            } else {
                mediumLayout
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [
                    Color(red: 0.93, green: 0.91, blue: 1.0),
                    Color(red: 1.0, green: 0.91, blue: 0.96)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var smallLayout: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("⚡ 待交 \(entry.snapshot.totalCount)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.49, green: 0.42, blue: 0.97))
                Spacer()
                Text(entry.snapshot.grade)
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(red: 0.49, green: 0.42, blue: 0.97), in: Capsule())
            }

            if let first = entry.snapshot.items.first {
                Spacer(minLength: 2)
                Text(first.course)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(first.title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .lineLimit(2)
                Text(countdownText(first.deadlineMs))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(urgencyColor(first.deadlineMs))
            } else {
                Spacer()
                Text("全部搞定啦 🎉")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                Text(entry.snapshot.cheer)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(4)
    }

    private var mediumLayout: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("最近待交（共 \(entry.snapshot.totalCount) 条）")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.49, green: 0.42, blue: 0.97))

                if entry.snapshot.items.isEmpty {
                    Spacer()
                    Text("没有即将截止的作业 🎉")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Spacer()
                } else {
                    ForEach(Array(entry.snapshot.items.prefix(2))) { item in
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(item.course) · \(countdownText(item.deadlineMs))")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(urgencyColor(item.deadlineMs))
                                .lineLimit(1)
                            Text(item.title)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("评级 \(entry.snapshot.grade)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("🔥 \(entry.snapshot.streakDays)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Text(entry.snapshot.cheer)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(4)
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(width: 136, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.56, green: 0.48, blue: 1.0),
                        Color(red: 1.0, green: 0.53, blue: 0.73)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
        .padding(4)
    }

    private func countdownText(_ deadlineMs: Int64) -> String {
        guard deadlineMs > 0 else { return "待定" }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let left = deadlineMs - nowMs
        if left <= 0 { return "已过期" }
        let hours = left / 3_600_000
        let days = hours / 24
        if days > 0 { return "剩 \(days)天\(hours % 24)h" }
        if hours > 0 { return "剩 \(hours)h" }
        return "剩 \(max(1, left / 60_000))m"
    }

    private func urgencyColor(_ deadlineMs: Int64) -> Color {
        guard deadlineMs > 0 else { return Color(red: 0.49, green: 0.42, blue: 0.97) }
        let hours = Double(deadlineMs - Int64(Date().timeIntervalSince1970 * 1000)) / 3_600_000.0
        if hours <= 24 { return .red }
        if hours <= 72 { return .orange }
        return Color(red: 0.49, green: 0.42, blue: 0.97)
    }
}

@main
struct CxhwWidget: Widget {
    let kind: String = "CxhwWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CxhwWidgetProvider()) { entry in
            CxhwWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("学习通作业小组件")
        .description("随时查看最近截止的作业、倒计时与 AI 督促。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
