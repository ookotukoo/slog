import Foundation

/// Фактическая точка ряда (e1RM, кг или session_load, AU). Дни без тренировок точек не имеют.
nonisolated struct AnalyticsPoint: Sendable, Equatable, Identifiable {
    let date: Date
    let value: Double

    var id: Date { date }
}
