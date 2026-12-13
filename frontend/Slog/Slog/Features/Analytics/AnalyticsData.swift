import Foundation

/// Ряды за период и результат анализа трендов для экрана графиков.
nonisolated struct AnalyticsData: Sendable, Equatable {
    let periodStart: Date
    let periodEnd: Date
    /// e1RM выбранного упражнения, кг — в порядке ответа сервера.
    let e1rmPoints: [AnalyticsPoint]
    /// session_load пользователя (сумма за день), AU — в порядке ответа сервера.
    let loadPoints: [AnalyticsPoint]
    let trendStatus: TrendStatus
    /// Наклоны — в % от среднего за неделю; nil, если регрессия не определена.
    let e1rmSlope: Double?
    let loadSlope: Double?
    let e1rmRSquared: Double?
}
