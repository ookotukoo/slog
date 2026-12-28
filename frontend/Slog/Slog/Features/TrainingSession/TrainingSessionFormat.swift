import Foundation

/// Ввод и отображение чисел тренировки в локали приложения.
nonisolated enum TrainingSessionFormat {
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

    /// «1 250,5 кг» — для сводок.
    static func weight(_ value: Double, locale: Locale = AppLocale.current) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        return String(localized: "training.format.weight_kg", defaultValue: "\(number)")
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
}
