import Foundation

nonisolated enum AnalyticsFormat {
    static let weakTrendText = String(localized: "analytics.trend.weak")

    /// «e1RM: +0,8%/нед, session_load: +1,5%/нед»; без тренда нагрузки — «—».
    static func trendSummary(e1rmSlope: Double, loadSlope: Double?, locale: Locale = AppLocale.current) -> String {
        let load = loadSlope.map { pctPerWeek($0, locale: locale) } ?? "—"
        return "e1RM: \(pctPerWeek(e1rmSlope, locale: locale)), session_load: \(load)"
    }

    static func pctPerWeek(_ value: Double, locale: Locale = AppLocale.current) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        // Округлённый ноль показываем без знака: «-0,0» выглядело бы как регресс.
        let rounded = (value * 10).rounded() / 10
        let shown = rounded == 0 ? 0 : rounded
        formatter.positivePrefix = shown == 0 ? "" : "+"
        let number = formatter.string(from: NSNumber(value: shown)) ?? "\(shown)"
        return String(localized: "analytics.trend.pct_per_week", defaultValue: "\(number)")
    }

    /// Подпись оси X — «дд.мм».
    static func axisDay(_ date: Date, calendar: Calendar = AppCalendar.current) -> String {
        let formatter = DateFormatter()
        formatter.locale = calendar.locale ?? AppLocale.current
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "dd.MM"
        return formatter.string(from: date)
    }

    /// Подпись правой оси: session_load — целые AU, тысячи с разделителем локали.
    static func load(_ value: Double, locale: Locale = AppLocale.current) -> String {
        value.rounded().formatted(.number.precision(.fractionLength(0)).locale(locale))
    }

    /// Подпись левой оси: e1RM, кг, до десятых.
    static func e1rm(_ value: Double, locale: Locale = AppLocale.current) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }
}
