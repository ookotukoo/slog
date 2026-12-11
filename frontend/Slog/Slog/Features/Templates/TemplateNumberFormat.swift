import Foundation

/// Ввод чисел шаблона в локали приложения. Вес — через общий `WeightFormat`.
nonisolated enum TemplateNumberFormat {
    static func roundedWeight(_ value: Double) -> Double {
        WeightFormat.roundToHundredths(value)
    }

    static func parseWeight(_ text: String, locale: Locale = AppLocale.current) -> Double? {
        WeightFormat.parseWeight(text, locale: locale)
    }

    /// «62,5» — для поля ввода, без единицы.
    static func weightText(_ value: Double, locale: Locale = AppLocale.current) -> String {
        WeightFormat.formatWeight(value, locale: locale)
    }

    /// Целое ≥ 0 только из ASCII-цифр; `nil` — не число.
    static func parseInt(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.allSatisfy(\.isASCII), let value = Int(trimmed), value >= 0 else {
            return nil
        }
        return value
    }
}
