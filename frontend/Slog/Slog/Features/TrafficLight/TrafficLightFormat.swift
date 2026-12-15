import Foundation

nonisolated enum TrafficLightFormat {
    /// ACWR: бэкенд округляет до десятых, поэтому лишний ноль не дописываем («1,3», но «1,42»).
    static func ratio(_ value: Double, locale: Locale = AppLocale.current) -> String {
        value.formatted(.number.precision(.fractionLength(1...2)).locale(locale))
    }
}
