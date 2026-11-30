import Foundation

/// `MuscleGroupCoefSchema` — элемент `muscle_group_in_exercise` и ответа тепловой карты.
nonisolated struct MuscleGroupCoefficient: Codable, Sendable, Equatable, Identifiable {
    /// id группы мышц.
    let id: Int
    /// Денормализованное имя — как прислал клиент при создании упражнения.
    let name: String
    /// В упражнении — доля участия группы; в тепловой карте — Σ (доля × число подходов).
    let coefficient: Double
}
