import EventKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var calendars: [EKCalendar] = []
    @State private var hasCalAccess = CalendarSyncer.hasAccess()
    @State private var showLoginSheet = false
    @State private var showManualAdd = false
    @State private var showWipeConfirm = false
    @State private var showDebug = false
    @State private var showLlmAdvanced = false
    @State private var versionTapCount = 0
    @State private var hapticCount = 0

    private let dayOptions = [1, 2, 3, 5, 7]

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdropView()

                ScrollView {
                    VStack(spacing: 16) {
                        accountCard
                        calendarCard
                        syncAndAICard
                        toolsCard
                        versionFooter
                    }
                    .padding(16)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") {
                        store.save()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sensoryFeedback(.selection, trigger: hapticCount)
            .sheet(isPresented: $showLoginSheet) {
                LoginWebView(mode: .login)
            }
            .sheet(isPresented: $showManualAdd) {
                NavigationStack {
                    AssignmentDetailView(existingEntry: nil, zoomNamespace: nil)
                }
            }
            .sheet(isPresented: $showDebug) {
                DebugView()
            }
            .confirmationDialog("确定清空全部日历事件与待办记录吗？", isPresented: $showWipeConfirm, titleVisibility: .visible) {
                Button("全部清空（含系统日历中带助手标记的事件）", role: .destructive) {
                    Task { await store.wipeCalendar() }
                }
                Button("取消", role: .cancel) {}
            }
            .onAppear {
                refreshCalendars()
            }
        }
    }

    private var accountCard: some View {
        @Bindable var bindableStore = store
        return HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Theme.heroGradient)
                    .frame(width: 50, height: 50)
                if !store.prefs.userAvatar.isEmpty, let url = URL(string: store.prefs.userAvatar) {
                    AsyncImage(url: url) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        Image(systemName: "person.fill").foregroundStyle(.white)
                    }
                    .frame(width: 50, height: 50)
                    .clipShape(Circle())
                } else {
                    Text(store.prefs.userName.isEmpty ? "学" : String(store.prefs.userName.prefix(1)))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(store.prefs.isLoggedIn ? (store.prefs.userName.isEmpty ? "学习通已登录" : store.prefs.userName) : "未登录学习通")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text(store.prefs.isLoggedIn ? "Cookie 凭证有效 · 点击可重新登录" : "登录后才能同步作业到系统日历")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }

            Spacer()

            Button(store.prefs.isLoggedIn ? "重新登录" : "去登录") {
                showLoginSheet = true
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.primaryPurple)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var calendarCard: some View {
        @Bindable var s = store
        return VStack(alignment: .leading, spacing: 14) {
            Text("系统日历与提前提醒")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primaryPurple)

            Toggle("同步时写入 iPhone 系统日历", isOn: $s.prefs.writeCalendar)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .tint(Theme.primaryPurple)

            if !hasCalAccess {
                Button {
                    Task {
                        let ok = await CalendarSyncer.requestAccess()
                        hasCalAccess = ok
                        refreshCalendars()
                    }
                } label: {
                    Label("授权读取与写入系统日历", systemImage: "calendar.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.primaryPurple)
            } else if !calendars.isEmpty {
                HStack {
                    Text("写入日历")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Picker("写入日历", selection: $s.prefs.calendarIdentifier) {
                        Text("自动（学习通作业）").tag("")
                        ForEach(calendars, id: \.calendarIdentifier) { cal in
                            Text(cal.title).tag(cal.calendarIdentifier)
                        }
                    }
                    .labelsHidden()
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("提前提醒天数（可多选）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)

                HStack(spacing: 8) {
                    ForEach(dayOptions, id: \.self) { day in
                        let selected = store.prefs.remindDays.contains(day)
                        Button {
                            toggleDay(day)
                        } label: {
                            Text("\(day) 天")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                        }
                        .buttonStyle(.glass)
                        .tint(selected ? Theme.primaryPurple : .secondary)
                    }
                }
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var syncAndAICard: some View {
        @Bindable var s = store
        return VStack(alignment: .leading, spacing: 14) {
            Text("同步策略与 AI 助手")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primaryPurple)

            Toggle("抓取作业正文详情（用于准确截止时间）", isOn: $s.prefs.fetchDetail)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .tint(Theme.primaryPurple)

            Toggle("温和防风控模式（减慢请求频率）", isOn: $s.prefs.gentleMode)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .tint(Theme.primaryPurple)

            Toggle("启用 AI 总结 / 课程名纠偏 / 作业评价", isOn: $s.prefs.llmEnabled)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .tint(Theme.primaryPurple)

            DisclosureGroup("自定义模型接口（默认已内置，可留空）", isExpanded: $showLlmAdvanced) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("API Base URL", text: $s.prefs.llmBase)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                    TextField("模型名称（默认 deepseek-chat）", text: $s.prefs.llmModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                    SecureField("自定义 API Key（留空用内置密钥）", text: $s.prefs.customLlmKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(.top, 8)
            }
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.ink)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var toolsCard: some View {
        VStack(spacing: 10) {
            Button {
                showManualAdd = true
            } label: {
                Label("手动添加一条作业 / 考试", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)
            .tint(Theme.primaryPurple)

            Button(role: .destructive) {
                showWipeConfirm = true
            } label: {
                Label("清空全部已同步日程", systemImage: "trash")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)

            if store.prefs.isLoggedIn {
                Button(role: .destructive) {
                    Task { await store.logout() }
                } label: {
                    Label("退出学习通登录", systemImage: "rectangle.portrait.and.arrow.right")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glass)
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var versionFooter: some View {
        Text("学习通作业助手 · iOS 26 原生液态玻璃版 v2.16.0")
            .font(.caption)
            .foregroundStyle(Theme.inkMuted)
            .padding(.vertical, 12)
            .onTapGesture {
                versionTapCount += 1
                if versionTapCount >= 5 {
                    versionTapCount = 0
                    showDebug = true
                }
            }
    }

    private func toggleDay(_ day: Int) {
        hapticCount += 1
        var set = Set(store.prefs.remindDays)
        if set.contains(day) {
            if set.count > 1 { set.remove(day) }
        } else {
            set.insert(day)
        }
        store.prefs.remindDays = set.sorted()
        store.save()
    }

    private func refreshCalendars() {
        hasCalAccess = CalendarSyncer.hasAccess()
        if hasCalAccess {
            calendars = CalendarSyncer.writableCalendars()
        }
    }
}
