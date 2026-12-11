import Foundation

/// Коэффициент участия группы мышц: те же правила ввода, что у веса,
/// но без округления до сотых и без отсечения отрицательных — их отсекает валидация формы.
nonisolated enum CoefficientFormat {
    static func string(_ value: Double, locale: Locale = AppLocale.current) -> String {
        WeightFormat.formatWeight(value, locale: locale)
    }

    /// `nil` — не число.
    static func parse(_ text: String, locale: Locale = AppLocale.current) -> Double? {
        WeightFormat.parseDecimal(text, locale: locale)
    }
}
