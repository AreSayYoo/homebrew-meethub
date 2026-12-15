import Foundation

public enum CalendarPlanning {
    public static func week(containing date: Date, calendar: Calendar = .current) -> [Date] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
    public static func monthGrid(containing date: Date, calendar: Calendar = .current) -> [Date] {
        guard let month = calendar.dateInterval(of: .month, for: date),
              let first = week(containing: month.start, calendar: calendar).first,
              let lastDay = calendar.date(byAdding: .day, value: -1, to: month.end),
              let last = week(containing: lastDay, calendar: calendar).last else { return [] }
        let count = calendar.dateComponents([.day], from: first, to: last).day ?? 0
        return (0...max(0, count)).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }
    public static func overlaps(day: Date, start: Date, end: Date, calendar: Calendar = .current) -> Bool {
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return false }
        return start < interval.end && (end > interval.start || (start == end && start >= interval.start))
    }
    public static func reminderDate(start: Date, now: Date, minutes: Int) -> Date? {
        guard minutes > 0, start > now else { return nil }
        let date = start.addingTimeInterval(-Double(minutes) * 60)
        return date > now ? date : nil
    }
}
