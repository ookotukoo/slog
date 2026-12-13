import Foundation

/// `MuscleGroupCoefSchemaForMuscleMap` — нагрузка группы мышц за 7 дней.
/// Не путать с `MuscleGroupCoefficient` (доля в упражнении, `0 < k ≤ 1`).
nonisolated struct MuscleGroupLoad: Decodable, Sendable, Equatable, Identifiable {
    /// id группы мышц.
    let id: Int
    let name: String
    /// Σ (доля группы в упражнении × число подходов), AU, верхней границы нет.
    let coefficient: Double
}
