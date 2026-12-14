import SwiftUI

struct HistoryView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdropView()

                ScrollView {
                    VStack(spacing: 16) {
                        gradeHeroCard

                        if store.prefs.history.isEmpty {
                            emptyStateCard
                        } else {
                            ForEach(store.prefs.history) { record in
                                historyRow(record)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("历史作业与自评")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private var gradeHeroCard: some View {
        let s = store.stats
        return HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(.white.opacity(0.24))
                    .frame(width: 72, height: 72)
                    .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1.5))
                Text(s.grade)
                    .font(.system(size: 36, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("当前综合评级：\(s.grade)（\(Int(s.score.rounded())) 分）")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("累计完成 \(s.totalCount) 次 · 独立 \(s.independentCount) 次 · 连续提前 \(s.streakDays) 次")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
                Text("平均提前：\(String(format: "%.1f", s.avgEarlyHours)) 小时")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
            Spacer()
        }
        .padding(18)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .glassEffect(.regular.tint(Theme.primaryPurple.opacity(0.2)), in: .rect(cornerRadius: 26))
        .shadow(color: Theme.primaryPurple.opacity(0.28), radius: 14, y: 6)
    }

    private var emptyStateCard: some View {
        VStack(spacing: 8) {
            Text("🌱 还没有已完成记录")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink)
            Text("在首页长按作业或进详情提交证明，或在学习通交完后点一次同步，就会自动记入这里并加分！")
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Theme.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(26)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func historyRow(_ rec: HistoryRecord) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if let img = StatsManager.loadProofImage(fileNameOrPath: rec.imagePath) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.primaryPurple.opacity(0.14))
                        .frame(width: 56, height: 72)
                    Text(rec.independent ? "✅" : "⚠️")
                        .font(.title2)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(rec.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Spacer()
                    Text(rec.earlyMs > 0 ? "提前 \(max(1, rec.earlyMs / 3_600_000))h" : "卡点")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(rec.independent ? Theme.successGreen : Theme.urgentRed)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .glassEffect(.regular, in: .capsule)
                }

                if !rec.course.isEmpty {
                    Text(rec.course)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.primaryPurple)
                }

                Text(rec.message)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Theme.inkSecondary)
                    .lineSpacing(3)

                Text("完成于 \(Parse.fmtDateTime(rec.doneAtMs))")
                    .font(.caption2)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
