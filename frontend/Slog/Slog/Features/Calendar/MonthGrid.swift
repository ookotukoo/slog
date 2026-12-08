import Foundation

/// Раскладка месяца по неделям с учётом `firstWeekday` календаря.
nonisolated struct MonthGrid: Equatable, Sendable {
    struct Day: Hashable, Identifiable, Sendable {
        let date: Date
        let isInMonth: Bool

        var id: Date { date }
    }

    static let columnCount = 7
    // Всегда 6 недель: высота сетки не прыгает при листании месяцев.
    static let rowCount = 6

    /// Первое число месяца, 00:00.
    let month: Date
    let days: [Day]
    /// Короткие названия дней недели, начиная с `firstWeekday`.
    let weekdaySymbols: [String]

    var firstDay: Date { days[0].date }
    var lastDay: Date { days[days.count - 1].date }

    init(month: Date, calendar: Calendar) {
        let start = calendar.dateInterval(of: .month, for: month)?.start ?? calendar.startOfDay(for: month)
        let weekday = calendar.component(.weekday, from: start)
        let leadingDays = (weekday - calendar.firstWeekday + Self.columnCount) % Self.columnCount
        let gridStart = calendar.date(byAdding: .day, value: -leadingDays, to: start) ?? start

        self.month = start
        self.days = (0..<(Self.columnCount * Self.rowCount)).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: gridStart) else { return nil }
            return Day(date: date, isInMonth: calendar.isDate(date, equalTo: start, toGranularity: .month))
        }

        let symbols = calendar.shortWeekdaySymbols
        let shift = calendar.firstWeekday - 1
        self.weekdaySymbols = Array(symbols[shift...] + symbols[..<shift])
    }
}
