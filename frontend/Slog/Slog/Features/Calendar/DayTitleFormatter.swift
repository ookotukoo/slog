import Foundation

/// Заголовок дня вида «7 декабря 2026, понедельник»: названия месяца и дня недели берутся из локали.
nonisolated struct DayTitleFormatter {
    private let formatter: DateFormatter

    init(locale: Locale = AppLocale.current, timeZone: TimeZone = .current) {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.calendar = AppCalendar.current
        // В формате (не standalone) MMMM даёт родительный падеж: «декабря».
        formatter.dateFormat = "d MMMM y, EEEE"
        self.formatter = formatter
    }

    func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    /// «8 декабря» — короткий заголовок дня (навбар DayDetail, VoiceOver-метка ячейки календаря).
    static func dayMonth(from date: Date, locale: Locale = AppLocale.current) -> String {
        date.formatted(.dateTime.day().month(.wide).locale(locale))
    }
}
