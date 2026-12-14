import SwiftUI

struct CalendarMonthView: View {
    let items: [SyncEntry]
    let onSelect: (SyncEntry) -> Void

    @State private var displayedMonth: Date = Calendar.current.startOfDay(for: Date())
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: Date())
    @State private var tapTrigger: Int = 0

    private let cal = Calendar(identifier: .gregorian)
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    var body: some View {
        VStack(spacing: 14) {
            monthHeaderCard
            calendarGridCard
            selectedDaySection
        }
        .sensoryFeedback(.selection, trigger: tapTrigger)
    }

    private var monthHeaderCard: some View {
        HStack {
            Button {
                shiftMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.glass)

            Spacer()

            Text(monthTitle)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())

            Spacer()

            Button {
                shiftMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.glass)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private var calendarGridCard: some View {
        VStack(spacing: 10) {
            HStack {
                ForEach(weekdays, id: \.self) { wd in
                    Text(wd)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.inkSecondary)
                        .frame(maxWidth: .infinity)
                }
            }

            let days = daysInGrid()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 8) {
                ForEach(days.indices, id: \.self) { idx in
                    if let day = days[idx] {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func dayCell(_ day: Date) -> some View {
        let dayStart = cal.startOfDay(for: day)
        let isSelected = cal.isDate(dayStart, inSameDayAs: selectedDay)
        let isToday = cal.isDateInToday(dayStart)
        let dayItems = items(on: dayStart)

        return Button {
            tapTrigger += 1
            withAnimation(.spring(duration: 0.34, bounce: 0.3)) {
                selectedDay = dayStart
            }
        } label: {
            VStack(spacing: 3) {
                Text("\(cal.component(.day, from: dayStart))")
                    .font(.system(size: 14, weight: isSelected || isToday ? .bold : .medium, design: .rounded))
                    .foregroundStyle(isSelected ? .white : (isToday ? Theme.primaryPurple : Theme.ink))

                HStack(spacing: 3) {
                    ForEach(Array(dayItems.prefix(3))) { item in
                        Circle()
                            .fill(isSelected ? .white : Theme.urgencyColor(for: item.deadlineMs))
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.heroGradient)
                        .shadow(color: Theme.primaryPurple.opacity(0.35), radius: 6, y: 2)
                } else if isToday {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.primaryPurple.opacity(0.45), lineWidth: 1.2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var selectedDaySection: some View {
        let dayItems = items(on: selectedDay)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(selectedDayHeading)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(dayItems.count) 条")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .padding(.horizontal, 4)

            if dayItems.isEmpty {
                HStack {
                    Spacer()
                    Text("这天没有待交作业，可以偷个懒～")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(Theme.inkSecondary)
                    Spacer()
                }
                .padding(.vertical, 22)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
            } else {
                ForEach(dayItems) { item in
                    Button {
                        onSelect(item)
                    } label: {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Theme.urgencyColor(for: item.deadlineMs))
                                .frame(width: 4, height: 42)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                Text("\(item.effectiveDisplayName) · \(Parse.fmtTime(item.deadlineMs)) 截止")
                                    .font(.system(size: 13, design: .rounded))
                                    .foregroundStyle(Theme.inkSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.inkMuted)
                        }
                        .padding(14)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var monthTitle: String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "yyyy 年 M 月"
        return df.string(from: displayedMonth)
    }

    private var selectedDayHeading: String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M 月 d 日 EEEE"
        return df.string(from: selectedDay)
    }

    private func shiftMonth(by delta: Int) {
        tapTrigger += 1
        if let next = cal.date(byAdding: .month, value: delta, to: displayedMonth) {
            withAnimation(.spring(duration: 0.36, bounce: 0.25)) {
                displayedMonth = next
            }
        }
    }

    private func items(on day: Date) -> [SyncEntry] {
        items.filter { item in
            guard item.deadlineMs > 0 else { return false }
            let d = Date(timeIntervalSince1970: Double(item.deadlineMs) / 1000.0)
            return cal.isDate(d, inSameDayAs: day)
        }
    }

    private func daysInGrid() -> [Date?] {
        guard let monthInterval = cal.dateInterval(of: .month, for: displayedMonth),
              let firstWeekDay = cal.dateComponents([.weekday], from: monthInterval.start).weekday,
              let range = cal.range(of: .day, in: .month, for: displayedMonth) else {
            return []
        }
        var grid: [Date?] = Array(repeating: nil, count: max(0, firstWeekDay - 1))
        for dayNum in range {
            if let d = cal.date(byAdding: .day, value: dayNum - 1, to: monthInterval.start) {
                grid.append(d)
            }
        }
        return grid
    }
}
