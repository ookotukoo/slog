import Foundation

/// Разбор ввода и отображение веса в локали приложения. Общие правила для всех фич.
nonisolated enum WeightFormat {
    /// Вес хранится с точностью до сотых — шаг блинов 0,25 кг, мельче не бывает.
    static func roundToHundredths(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    /// Вес ≥ 0, округлённый до сотых; `nil` — не число или отрицательное.
    static func parseWeight(_ string: String, locale: Locale = AppLocale.current) -> Double? {
        guard let value = parseDecimal(string, locale: locale), value >= 0 else { return nil }
        return roundToHundredths(value)
    }

    /// Любое конечное число без округления; `nil` — не число.
    /// Принимает и `,`, и `.`: на decimalPad разделитель зависит от раскладки.
    static func parseDecimal(_ string: String, locale: Locale = AppLocale.current) -> Double? {
        let trimmed = string.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let formatter = makeFormatter(locale)
        let separator = formatter.decimalSeparator ?? ","
        let normalized = trimmed
            .replacingOccurrences(of: ",", with: separator)
            .replacingOccurrences(of: ".", with: separator)
        guard let value = formatter.number(from: normalized)?.doubleValue, value.isFinite else { return nil }
        return value
    }

    /// «62,5» — до сотых, без лишних нулей и без единицы.
    static func formatWeight(_ value: Double, locale: Locale = AppLocale.current) -> String {
        makeFormatter(locale).string(from: NSNumber(value: value)) ?? "\(value)"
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
