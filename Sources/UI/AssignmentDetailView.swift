import SwiftUI

struct AssignmentDetailView: View {
    let existingEntry: SyncEntry?
    let zoomNamespace: Namespace.ID?

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var course: String = ""
    @State private var titleName: String = ""
    @State private var deadlineDate: Date = Date().addingTimeInterval(2 * 86_400)
    @State private var hasPlanned: Bool = false
    @State private var plannedDate: Date = Date().addingTimeInterval(86_400)
    @State private var note: String = ""

    @State private var showProofSheet = false
    @State private var showPlanRejectedAlert = false
    @State private var showDeleteConfirm = false
    @State private var hapticSave = 0

    var body: some View {
        ZStack {
            AuroraBackdropView()

            ScrollView {
                VStack(spacing: 16) {
                    if let entry = existingEntry {
                        primaryProofBanner(entry)
                    }

                    formCard

                    if let entry = existingEntry {
                        nagAndActionCard(entry)
                        if !entry.summary.isEmpty || !entry.detail.isEmpty {
                            detailBodyCard(entry)
                        }
                    }

                    Spacer(minLength: 32)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
        }
        .navigationTitle(existingEntry == nil ? "手动添加作业" : "作业详情与计划")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if existingEntry == nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") {
                    Task { await saveChanges() }
                }
                .fontWeight(.semibold)
            }
        }
        .sensoryFeedback(.impact(flexibility: .solid), trigger: hapticSave)
        .alert("你想挂科吗？", isPresented: $showPlanRejectedAlert) {
            Button("立刻调早点", role: .cancel) {}
        } message: {
            Text("计划写完时间不能晚于或等于截止时间！必须在截止之前写完。")
        }
        .confirmationDialog("确定删除这条作业吗？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除（同时清理日历）", role: .destructive) {
                if let entry = existingEntry {
                    Task {
                        await store.deleteAssignment(key: entry.key)
                        dismiss()
                    }
                }
            }
            Button("取消", role: .cancel) {}
        }
        .sheet(isPresented: $showProofSheet) {
            if let entry = existingEntry {
                ProofView(entry: entry) {
                    dismiss()
                }
            }
        }
        .onAppear {
            loadInitialValues()
        }
    }

    private func primaryProofBanner(_ entry: SyncEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Circle()
                    .fill(Theme.urgencyColor(for: entry.deadlineMs))
                    .frame(width: 10, height: 10)
                Text(Parse.countdown(entry.deadlineMs))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.urgencyColor(for: entry.deadlineMs))
                Spacer()
                if !entry.status.isEmpty {
                    Text(entry.status)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .glassEffect(.regular, in: .capsule)
                }
            }

            Button {
                showProofSheet = true
            } label: {
                HStack(spacing: 8) {
                    Text("✅")
                    Text("我已写完 · 提交作业证明")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.successGreen)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("基本信息")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.inkSecondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("科目 / 课程")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.inkSecondary)
                TextField("如：高等数学（同济版）", text: $course)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("作业标题")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.inkSecondary)
                TextField("如：第三章课后习题", text: $titleName)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            DatePicker("截止时间", selection: $deadlineDate, displayedComponents: [.date, .hourAndMinute])
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.ink)
                .environment(\.locale, Locale(identifier: "zh_CN"))

            if existingEntry != nil {
                Divider().opacity(0.35)
                Toggle(isOn: $hasPlanned.animation(.spring(duration: 0.3))) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("计划写完时间")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.ink)
                        Text("到点单独推一次提醒（必须早于截止时间）")
                            .font(.caption2)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                }
                .tint(Theme.primaryPurple)

                if hasPlanned {
                    DatePicker(
                        "计划时间",
                        selection: $plannedDate,
                        in: ...deadlineDate.addingTimeInterval(-60),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("补充备注")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.inkSecondary)
                TextField("自己加的提醒或要求…", text: $note, axis: .vertical)
                    .lineLimit(2...5)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func nagAndActionCard(_ entry: SyncEntry) -> some View {
        let nagging = store.isNagging(key: entry.key)
        return VStack(spacing: 12) {
            Button {
                hapticSave += 1
                Task { await store.toggleNag(for: entry) }
            } label: {
                HStack {
                    Text(nagging ? "🔕 关闭到点狂催（AI 毒舌连环提醒已开）" : "🔔 开启到点狂催（截稿前 8 小时升级提醒）")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Spacer()
                }
                .padding(.vertical, 6)
            }
            .buttonStyle(.glass)
            .tint(nagging ? Theme.urgentRed : Theme.primaryPurple)

            Button(role: .destructive) {
                showDeleteConfirm = true
            } label: {
                HStack {
                    Image(systemName: "trash")
                    Text("删除这条作业与日历日程")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.glass)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func detailBodyCard(_ entry: SyncEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !entry.summary.isEmpty && !Parse.looksLikeNoise(entry.summary) {
                Text("✨ AI 提炼要点")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryPurple)
                Text(entry.summary)
                    .font(.system(size: 14, design: .rounded))
                    .foregroundStyle(Theme.ink)
            }
            if !entry.detail.isEmpty {
                Text("📄 作业原文")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.inkSecondary)
                    .padding(.top, 4)
                Text(entry.detail)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Theme.inkSecondary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func loadInitialValues() {
        guard let entry = existingEntry else { return }
        course = entry.course
        titleName = entry.effectiveDisplayName
        if entry.deadlineMs > 0 {
            deadlineDate = Date(timeIntervalSince1970: Double(entry.deadlineMs) / 1000.0)
        }
        if entry.plannedMs > 0 {
            hasPlanned = true
            plannedDate = Date(timeIntervalSince1970: Double(entry.plannedMs) / 1000.0)
        } else {
            hasPlanned = false
            plannedDate = deadlineDate.addingTimeInterval(-6 * 3600)
        }
        note = entry.note
    }

    private func saveChanges() async {
        let dlMs = Int64(deadlineDate.timeIntervalSince1970 * 1000)
        if let entry = existingEntry {
            if hasPlanned {
                let pMs = Int64(plannedDate.timeIntervalSince1970 * 1000)
                if pMs >= dlMs {
                    showPlanRejectedAlert = true
                    return
                }
                await store.updateAssignment(key: entry.key, course: course, name: titleName, deadlineMs: dlMs, note: note)
                let ok = await store.setPlanned(key: entry.key, planMs: pMs)
                if !ok {
                    showPlanRejectedAlert = true
                    return
                }
            } else {
                await store.updateAssignment(key: entry.key, course: course, name: titleName, deadlineMs: dlMs, note: note)
                _ = await store.setPlanned(key: entry.key, planMs: 0)
            }
            hapticSave += 1
            dismiss()
        } else {
            let finalName = titleName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !finalName.isEmpty else {
                store.toastMessage = "请先填写作业标题"
                return
            }
            await store.addManualAssignment(course: course, name: finalName, deadlineMs: dlMs, note: note)
            hapticSave += 1
            dismiss()
        }
    }
}
