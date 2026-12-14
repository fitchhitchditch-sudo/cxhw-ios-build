import SwiftUI

struct MainView: View {
    @Environment(AppStore.self) private var store

    @Namespace private var zoomNS
    @State private var selectedTab: DashboardTab = .byDate
    @State private var selectedEntry: SyncEntry?

    @State private var showLoginSheet = false
    @State private var showAntispiderSheet = false
    @State private var showSettingsSheet = false
    @State private var showHistorySheet = false
    @State private var showManualAddSheet = false
    @State private var showDebugSheet = false
    @State private var proofTarget: SyncEntry?
    @State private var planTarget: SyncEntry?
    @State private var planDateDraft: Date = Date()
    @State private var showPlanRejectedAlert = false

    @State private var renameCourseTarget: String?
    @State private var renameCourseText: String = ""

    @State private var mascotTapCount = 0
    @State private var syncTapCount = 0

    var body: some View {
        ZStack(alignment: .top) {
            AuroraBackdropView()

            ScrollView {
                VStack(spacing: 16) {
                    heroCard
                    sectionHeadingRow
                    LiquidSegmentedControl(selection: $selectedTab)

                    tabBody
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))

                    Spacer(minLength: 96)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .scrollIndicators(.hidden)

            if let msg = store.toastMessage {
                toastPill(msg)
                    .padding(.top, 8)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .safeAreaInset(edge: .bottom) {
            floatingBottomDock
        }
        .navigationDestination(item: $selectedEntry) { entry in
            AssignmentDetailView(existingEntry: entry, zoomNamespace: zoomNS)
                .navigationTransition(.zoom(sourceID: entry.key, in: zoomNS))
        }
        .sensoryFeedback(.impact(flexibility: .solid), trigger: syncTapCount)
        .sheet(isPresented: $showLoginSheet) {
            LoginWebView(mode: .login)
        }
        .sheet(isPresented: $showAntispiderSheet) {
            LoginWebView(mode: .antispider)
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsView()
        }
        .sheet(isPresented: $showHistorySheet) {
            HistoryView()
        }
        .sheet(isPresented: $showManualAddSheet) {
            NavigationStack {
                AssignmentDetailView(existingEntry: nil, zoomNamespace: nil)
            }
        }
        .sheet(isPresented: $showDebugSheet) {
            DebugView()
        }
        .sheet(item: $proofTarget) { entry in
            ProofView(entry: entry) {}
        }
        .sheet(item: $planTarget) { entry in
            planTimeSheet(for: entry)
        }
        .alert("修改课程名称", isPresented: Binding(
            get: { renameCourseTarget != nil },
            set: { if !$0 { renameCourseTarget = nil } }
        )) {
            TextField("新的课程名称", text: $renameCourseText)
            Button("取消", role: .cancel) { renameCourseTarget = nil }
            Button("保存") {
                if let old = renameCourseTarget {
                    store.renameCourse(oldName: old, newName: renameCourseText)
                }
                renameCourseTarget = nil
            }
        } message: {
            Text("将把「\(renameCourseTarget ?? "")」下所有作业的课程名一起改掉。")
        }
        .task(id: store.toastMessage) {
            guard store.toastMessage != nil else { return }
            try? await Task.sleep(for: .seconds(3.6))
            withAnimation(.spring(duration: 0.35)) {
                store.toastMessage = nil
            }
        }
    }

    // MARK: - Hero Card

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("学习通作业助手")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("作业自动进日历 · 提前 1/2/3/5 天提醒")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                }
                Spacer()
                MascotView(size: 54)
                    .onTapGesture {
                        mascotTapCount += 1
                        if mascotTapCount >= 5 {
                            mascotTapCount = 0
                            showDebugSheet = true
                        }
                    }
            }

            // Frosted pill summary inside hero card
            HStack(spacing: 8) {
                if store.isSyncing {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.85)
                }
                Text(statusBannerText)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(0.32), lineWidth: 1)
            )

            HStack {
                if store.stats.totalCount > 0 {
                    Text("✨ 已连续 \(store.stats.streakDays) 次提前完成 · 评级 \(store.stats.grade)")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                } else if !store.prefs.isLoggedIn {
                    Button {
                        showLoginSheet = true
                    } label: {
                        Text("🔐 点击先登录学习通")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    }
                    .buttonStyle(.glass)
                    .tint(.white)
                }

                Spacer()

                if store.showAntispiderButton {
                    Button {
                        showAntispiderSheet = true
                    } label: {
                        Text("🛡 去验证")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .buttonStyle(.glass)
                    .tint(.orange)
                }
            }
        }
        .padding(18)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .glassEffect(.regular.tint(Theme.primaryPurple.opacity(0.16)), in: .rect(cornerRadius: 28))
        .shadow(color: Theme.primaryPurple.opacity(0.28), radius: 16, y: 8)
    }

    private var statusBannerText: String {
        if store.isSyncing && !store.syncProgressText.isEmpty {
            return "\(store.syncProgressText) (\(store.syncProgressPercent)%)"
        }
        if !store.prefs.isLoggedIn {
            return "尚未登录学习通 · 点击下方去登录或点「+」手动加一条"
        }
        let who = store.prefs.userName.isEmpty ? "已登录学习通" : "已登录 \(store.prefs.userName)"
        let syncTime = store.prefs.lastSyncAtMs > 0 ? Parse.fmtDateTime(store.prefs.lastSyncAtMs) : "未同步"
        return "\(who) · \(syncTime)\n\(store.prefs.lastStatus)"
    }

    // MARK: - Section Heading

    private var sectionHeadingRow: some View {
        HStack(spacing: 8) {
            Text("\(selectedTab.title) · \(store.sortedAssignments.count) 条")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())

            Spacer()

            Button {
                showManualAddSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.primaryPurple)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.glass)

            Button {
                showHistorySheet = true
            } label: {
                HStack(spacing: 4) {
                    Text("📜")
                    Text("历史作业")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }
            .buttonStyle(.glass)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Tab Views

    @ViewBuilder
    private var tabBody: some View {
        switch selectedTab {
        case .byDate:
            byDateList
        case .byCourse:
            byCourseList
        case .calendar:
            CalendarMonthView(items: store.sortedAssignments) { entry in
                selectedEntry = entry
            }
        }
    }

    private var byDateList: some View {
        Group {
            if store.sortedAssignments.isEmpty {
                emptyHomeCard
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(store.sortedAssignments) { entry in
                        assignmentCard(entry)
                    }
                }
            }
        }
    }

    private var byCourseList: some View {
        Group {
            if store.groupedByCourse.isEmpty {
                emptyHomeCard
            } else {
                LazyVStack(spacing: 14) {
                    ForEach(store.groupedByCourse, id: \.course) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            courseHeaderCard(
                                course: group.course,
                                cover: group.cover,
                                count: group.items.count,
                                nearestMs: group.items.first?.deadlineMs ?? 0
                            )

                            ForEach(group.items) { entry in
                                assignmentCard(entry)
                            }
                        }
                    }
                }
            }
        }
    }

    private func courseHeaderCard(course: String, cover: String, count: Int, nearestMs: Int64) -> some View {
        HStack(spacing: 12) {
            if !cover.isEmpty, let url = URL(string: cover) {
                AsyncImage(url: url) { img in
                    img.resizable().scaledToFill()
                } placeholder: {
                    courseInitialBadge(course)
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                courseInitialBadge(course)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(course)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                let nearestText = nearestMs > 0 ? "最近 \(Parse.countdown(nearestMs))截止" : "时间待定"
                Text("\(count) 个作业 · \(nearestText)")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
            Spacer()
        }
        .padding(12)
        .glassEffect(.regular.tint(Theme.primaryPurple.opacity(0.08)), in: .rect(cornerRadius: 20))
        .contextMenu {
            Button {
                renameCourseText = course
                renameCourseTarget = course
            } label: {
                Label("修改课程名称", systemImage: "pencil")
            }
        }
    }

    private func courseInitialBadge(_ course: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.heroGradient)
                .frame(width: 44, height: 44)
            Text(String(course.prefix(1)))
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
    }

    private func assignmentCard(_ entry: SyncEntry) -> some View {
        let urgency = Theme.urgencyColor(for: entry.deadlineMs)
        let isNagging = store.isNagging(key: entry.key)

        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(urgency)
                .frame(width: 4.5)
                .padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(entry.title)
                        .font(.system(size: 15.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isNagging {
                        Text("🔔")
                            .font(.caption)
                    }
                }

                if entry.deadlineMs > 0 {
                    Text("截止 \(Parse.fmtDateTime(entry.deadlineMs)) · \(Parse.countdown(entry.deadlineMs))")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(urgency)
                }

                if entry.plannedMs > 0 {
                    Text("计划 \(Parse.fmtDateTime(entry.plannedMs)) 完成")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.primaryPurple)
                }

                Text(subtitleLine(entry))
                    .font(.system(size: 12.5, design: .rounded))
                    .foregroundStyle(Theme.inkSecondary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        .matchedTransitionSource(id: entry.key, in: zoomNS)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture {
            selectedEntry = entry
        }
        .contextMenu {
            Button {
                proofTarget = entry
            } label: {
                Label("✅ 我已写完 · 提交作业证明", systemImage: "checkmark.seal.fill")
            }

            Button {
                let fallbackPlan = entry.deadlineMs > 0
                    ? Date(timeIntervalSince1970: Double(entry.deadlineMs) / 1000.0).addingTimeInterval(-6 * 3600)
                    : Date().addingTimeInterval(3600)
                planDateDraft = entry.plannedMs > 0
                    ? Date(timeIntervalSince1970: Double(entry.plannedMs) / 1000.0)
                    : fallbackPlan
                planTarget = entry
            } label: {
                Label("⏰ 设定计划写完时间", systemImage: "clock.badge.checkmark")
            }

            Button {
                Task { await store.toggleNag(for: entry) }
            } label: {
                Label(
                    isNagging ? "🔕 关闭到点狂催" : "🔔 开启到点狂催",
                    systemImage: isNagging ? "bell.slash" : "bell.badge.fill"
                )
            }

            Button {
                selectedEntry = entry
            } label: {
                Label("✏️ 编辑详情", systemImage: "pencil")
            }

            Divider()

            Button(role: .destructive) {
                Task { await store.deleteAssignment(key: entry.key) }
            } label: {
                Label("🗑 删除", systemImage: "trash")
            }
        }
    }

    private func subtitleLine(_ entry: SyncEntry) -> String {
        let base = "\(entry.course) · \(entry.effectiveDisplayName)"
        if !entry.status.isEmpty && entry.status != "未交" {
            return "\(base) · \(entry.status)"
        }
        return base
    }

    private var emptyHomeCard: some View {
        VStack(spacing: 12) {
            Text(store.prefs.isLoggedIn ? "✨ 当前没有待交作业" : "👋 先登录学习通账号")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink)
            Text(store.prefs.isLoggedIn
                 ? "点击下方「⚡ 立即同步」刷新最新作业，或点右上角「+」手动加一条。"
                 : "登录后即可自动抓取未交作业并写入 iPhone 日历与提前提醒。")
                .font(.system(size: 13.5, design: .rounded))
                .foregroundStyle(Theme.inkSecondary)
                .multilineTextAlignment(.center)

            if !store.prefs.isLoggedIn {
                Button("立即登录学习通") {
                    showLoginSheet = true
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.primaryPurple)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    // MARK: - Floating Liquid Glass Bottom Dock

    private var floatingBottomDock: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    syncTapCount += 1
                    if !store.prefs.isLoggedIn {
                        showLoginSheet = true
                    } else {
                        Task { await store.syncNow() }
                    }
                } label: {
                    HStack(spacing: 7) {
                        if store.isSyncing {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.85)
                            Text("同步中 \(store.syncProgressPercent)%")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                        } else {
                            Text("⚡")
                            Text(store.prefs.isLoggedIn ? "立即同步" : "去登录")
                                .font(.system(size: 15.5, weight: .bold, design: .rounded))
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.primaryPurple)
                .disabled(store.isSyncing)

                Button {
                    showSettingsSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "gearshape.fill")
                        Text("设置")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.glass)
            }
            .padding(6)
            .glassEffect(.regular, in: .capsule)
        }
        .padding(.bottom, 6)
    }

    // MARK: - Plan Time Sheet & Toast

    private func planTimeSheet(for entry: SyncEntry) -> some View {
        NavigationStack {
            ZStack {
                AuroraBackdropView()
                VStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.title)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text("截止时间：\(Parse.fmtDateTime(entry.deadlineMs))")
                            .font(.caption)
                            .foregroundStyle(Theme.urgentRed)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))

                    DatePicker(
                        "计划完成时间",
                        selection: $planDateDraft,
                        in: ...Date(timeIntervalSince1970: Double(max(entry.deadlineMs - 60_000, Parse.nowMs())) / 1000.0),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .datePickerStyle(.graphical)
                    .padding(12)
                    .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    .environment(\.locale, Locale(identifier: "zh_CN"))

                    Spacer()
                }
                .padding(16)
            }
            .navigationTitle("设定计划写完时间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { planTarget = nil }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确定") {
                        let planMs = Int64(planDateDraft.timeIntervalSince1970 * 1000)
                        if entry.deadlineMs > 0 && planMs >= entry.deadlineMs {
                            showPlanRejectedAlert = true
                            return
                        }
                        Task {
                            let ok = await store.setPlanned(key: entry.key, planMs: planMs)
                            if ok {
                                store.toastMessage = "已设定计划时间：\(Parse.fmtDateTime(planMs))"
                                planTarget = nil
                            } else {
                                showPlanRejectedAlert = true
                            }
                        }
                    }
                    .fontWeight(.bold)
                }
            }
            .alert("你想挂科吗？", isPresented: $showPlanRejectedAlert) {
                Button("改早一点", role: .cancel) {}
            } message: {
                Text("计划写完时间不能晚于或等于截止时间！")
            }
        }
    }

    private func toastPill(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular.interactive(), in: .capsule)
            .shadow(color: Theme.primaryPurple.opacity(0.18), radius: 10, y: 4)
            .onTapGesture {
                withAnimation { store.toastMessage = nil }
            }
    }
}
