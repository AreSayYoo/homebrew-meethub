#if os(macOS)
import SwiftUI
import EventKit
import AppKit
import MeetHubCore

struct CalendarWorkspace: View {
    @EnvironmentObject private var hub: Hub
    @State private var mode: Mode = .week
    enum Mode: String, CaseIterable { case day = "Day", week = "Week", month = "Month" }
    private var cal: Calendar { .current }
    private var dates: [Date] {
        switch mode {
        case .day: return [cal.startOfDay(for: hub.day)]
        case .week: return CalendarPlanning.week(containing: hub.day)
        case .month: return CalendarPlanning.monthGrid(containing: hub.day)
        }
    }
    private var heading: String {
        if mode == .week, let first = dates.first, let last = dates.last {
            return "\(first.formatted(.dateTime.month(.abbreviated).day())) – \(last.formatted(.dateTime.month(.abbreviated).day().year()))"
        }
        return mode == .month ? hub.day.formatted(.dateTime.month(.wide).year()) : hub.day.formatted(.dateTime.month(.wide).day().year())
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(heading).font(.title2.bold())
                Spacer()
                Picker("View", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 210)
                Button { move(-1) } label: { Image(systemName: "chevron.left") }
                Button("Today") { hub.day = cal.startOfDay(for: Date()) }
                Button { move(1) } label: { Image(systemName: "chevron.right") }
            }
            if mode != .day {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 6), count: 7), spacing: 6) {
                    ForEach(Array(dates.prefix(7)), id: \.self) { date in
                        Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    ForEach(dates, id: \.self) { date in dayCell(date) }
                }
            }
            HStack {
                Text(hub.day.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.title3.bold())
                Spacer()
                Text("\(hub.events.count) events · \(hub.events.filter { $0.link != nil }.count) links").font(.caption).foregroundStyle(.secondary)
            }
            if hub.events.isEmpty {
                Text(hub.status == .fullAccess ? "No events on this day." : "Connect Calendar to see events.").foregroundStyle(.secondary).padding(.vertical, 12)
            }
            ForEach(hub.events) { event in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 3).fill(event.link == nil ? Color.gray : Color.indigo).frame(width: 4, height: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(event.allDay ? "All day" : event.start.formatted(date: .omitted, time: .shortened)).font(.subheadline.monospacedDigit())
                        if !event.allDay { Text(event.end.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary) }
                    }.frame(width: 78, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(event.title).font(.headline)
                        Text([event.calendar, event.link?.provider.rawValue].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let link = event.link { JoinButtons(link: link, title: event.title) }
                }.padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }
    private func move(_ direction: Int) {
        let component: Calendar.Component = mode == .day ? .day : (mode == .week ? .weekOfYear : .month)
        if let date = cal.date(byAdding: component, value: direction, to: hub.day) { hub.day = date }
    }
    private func dayCell(_ date: Date) -> some View {
        let items = hub.gridEvents.filter { CalendarPlanning.overlaps(day: date, start: $0.start, end: $0.end) }
        let selected = cal.isDate(date, inSameDayAs: hub.day)
        let currentMonth = cal.isDate(date, equalTo: hub.day, toGranularity: .month)
        return Button { hub.day = date } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(date.formatted(.dateTime.day())).font(.subheadline.bold())
                        .foregroundStyle(cal.isDateInToday(date) ? Color.indigo : Color.primary)
                    Spacer(minLength: 0)
                    if !items.isEmpty { Text("\(items.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary) }
                }
                ForEach(Array(items.prefix(mode == .week ? 4 : 2))) { event in
                    Text(event.title).font(.caption2).lineLimit(1)
                        .padding(3).frame(maxWidth: .infinity, alignment: .leading)
                        .background(event.link == nil ? Color.gray.opacity(0.13) : Color.indigo.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                }
                let limit = mode == .week ? 4 : 2
                if items.count > limit { Text("+\(items.count - limit) more").font(.caption2).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }.padding(7).frame(maxWidth: .infinity, minHeight: mode == .week ? 135 : 92, alignment: .topLeading)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).stroke(selected ? Color.indigo : Color.clear, lineWidth: 2) }
                .opacity(mode == .month && !currentMonth ? 0.55 : 1)
        }.buttonStyle(.plain).accessibilityLabel("\(date.formatted(date: .complete, time: .omitted)), \(items.count) events")
    }
}
#endif
