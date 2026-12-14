import SwiftUI

struct DebugView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var lines: [String] = []
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdropView()

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        summaryCard
                        logsCard
                    }
                    .padding(16)
                }
            }
            .navigationTitle("运行日志与诊断")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = LogStore.shared.dumpText()
                        copied = true
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    }
                    Button(role: .destructive) {
                        LogStore.shared.clear()
                        lines = []
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
            .onAppear {
                lines = LogStore.shared.snapshotLines().reversed()
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("系统状态摘要")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("登录态：\(store.prefs.isLoggedIn ? "已登录" : "未登录") · 用户：\(store.prefs.userName.isEmpty ? "未知" : store.prefs.userName)")
                .font(.caption)
                .foregroundStyle(Theme.inkSecondary)
            Text("待办数：\(store.prefs.syncMap.count) · 催命调度：\(store.prefs.nagMap.count) · 完成记录：\(store.prefs.history.count)")
                .font(.caption)
                .foregroundStyle(Theme.inkSecondary)
            Text("缓存课程映射：\(store.prefs.courseMap.count) · 详情缓存：\(store.prefs.itemCache.count)")
                .font(.caption)
                .foregroundStyle(Theme.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    private var logsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            if lines.isEmpty {
                Text("暂无日志，去同步或操作一次看看。")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            } else {
                ForEach(lines.indices, id: \.self) { idx in
                    Text(lines[idx])
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}
