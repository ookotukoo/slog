import Foundation

nonisolated enum HeatmapFormat {
    /// Нагрузка, AU: сумма долей × подходов бывает дробной (0,5 × 3 = 1,5) — до десятых, без лишних нулей.
    static func load(_ value: Double, locale: Locale = AppLocale.current) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }
}
