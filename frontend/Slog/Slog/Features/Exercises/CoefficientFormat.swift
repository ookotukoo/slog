import Foundation

/// Коэффициент участия группы мышц: отображение и разбор ввода в локали приложения.
nonisolated enum CoefficientFormat {
    static func string(_ value: Double, locale: Locale = AppLocale.current) -> String {
        makeFormatter(locale).string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// `nil` — не число. Принимает и `,`, и `.`: на decimalPad разделитель зависит от раскладки.
    static func parse(_ text: String, locale: Locale = AppLocale.current) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let formatter = makeFormatter(locale)
        let separator = formatter.decimalSeparator ?? ","
        let normalized = trimmed
            .replacingOccurrences(of: ",", with: separator)
            .replacingOccurrences(of: ".", with: separator)
        guard let value = formatter.number(from: normalized)?.doubleValue, value.isFinite else { return nil }
        return value
    }

    private static func makeFormatter(_ locale: Locale) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter
    }
}
