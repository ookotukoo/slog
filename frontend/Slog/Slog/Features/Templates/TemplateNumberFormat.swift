import Foundation

/// Ввод чисел шаблона в локали приложения. Копия правил `TrainingSessionFormat`:
/// фичи не зависят друг от друга, вынос в Core — отдельной задачей (техдолг parseWeight).
nonisolated enum TemplateNumberFormat {
    /// Вес хранится с точностью до сотых — шаг блинов 0,25 кг, мельче не бывает.
    static func roundedWeight(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    /// `nil` — не число. Принимает и `,`, и `.`: на decimalPad разделитель зависит от раскладки.
    static func parseWeight(_ text: String, locale: Locale = AppLocale.current) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let formatter = makeWeightFormatter(locale)
        let separator = formatter.decimalSeparator ?? ","
        let normalized = trimmed
            .replacingOccurrences(of: ",", with: separator)
            .replacingOccurrences(of: ".", with: separator)
        guard let value = formatter.number(from: normalized)?.doubleValue, value.isFinite, value >= 0 else {
            return nil
        }
        return roundedWeight(value)
    }

    /// «62,5» — для поля ввода, без единицы.
    static func weightText(_ value: Double, locale: Locale = AppLocale.current) -> String {
        makeWeightFormatter(locale).string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// Целое ≥ 0 только из ASCII-цифр; `nil` — не число.
    static func parseInt(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.allSatisfy(\.isASCII), let value = Int(trimmed), value >= 0 else {
            return nil
        }
        return value
    }

    private static func makeWeightFormatter(_ locale: Locale) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter
    }
}
