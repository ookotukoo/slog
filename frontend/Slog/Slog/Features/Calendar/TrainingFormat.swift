import Foundation

/// Форматирование чисел тренировки для UI; разделитель дроби — из локали.
nonisolated enum TrainingFormat {
    /// «600 кг», «62,5 кг».
    static func weight(_ value: Double, locale: Locale = AppLocale.current) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        return String(localized: "calendar.format.weight_kg", defaultValue: "\(number)")
    }

    /// «1 ч 5 мин» — длительность тренировки из секунд.
    static func duration(seconds: Int, locale: Locale = AppLocale.current) -> String {
        Duration.seconds(seconds).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale)
        )
    }
}
