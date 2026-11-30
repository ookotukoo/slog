import Foundation

/// `TypeOfExercisesOutSchema` — тип упражнения из справочника.
nonisolated struct ExerciseType: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let name: String
}
