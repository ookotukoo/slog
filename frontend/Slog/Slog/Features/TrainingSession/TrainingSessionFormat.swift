import Foundation

/// Ввод и отображение чисел тренировки в локали приложения.
nonisolated enum TrainingSessionFormat {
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

    /// «1 250,5 кг» — для сводок.
    static func weight(_ value: Double, locale: Locale = AppLocale.current) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(locale)) + " кг"
    }

    static func parseReps(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.allSatisfy(\.isASCII), let value = Int(trimmed), value >= 0 else {
            return nil
        }
        return value
    }

    /// «01:23» до часа, «1:02:03» после.
    static func clock(seconds: Int) -> String {
        let total = max(0, seconds)
        let hours = total / 3600
        let minutes = total % 3600 / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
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
