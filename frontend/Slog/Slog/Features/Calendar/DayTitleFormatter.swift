import Foundation

/// Заголовок дня вида «7 декабря 2026, понедельник»: названия месяца и дня недели берутся из локали.
nonisolated struct DayTitleFormatter {
    private let formatter: DateFormatter

    init(locale: Locale = .current, timeZone: TimeZone = .current) {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.calendar = Calendar(identifier: .gregorian)
        // В формате (не standalone) MMMM даёт родительный падеж: «декабря».
        formatter.dateFormat = "d MMMM y, EEEE"
        self.formatter = formatter
    }

    func string(from date: Date) -> String {
        formatter.string(from: date)
    }
}
