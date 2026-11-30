import Foundation

/// `ExerciseDetails` — один подход (элемент `sets`).
nonisolated struct ExerciseSet: Codable, Sendable, Equatable {
    /// Номер подхода, начиная с 1.
    let approachNumber: Int
    /// Кг; `0` — собственный вес. С сервера приходит и как `60`, и как `60.0`.
    let weight: Double
    let repetitions: Int
    /// Отдых после подхода, секунды; `0` сервер не принимает.
    let rest: Int
}
