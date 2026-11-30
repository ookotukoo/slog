import Foundation

/// `ExercisesSchema` — пользовательское или глобальное упражнение.
nonisolated struct Exercise: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let name: String
    let createdBy: Int
    let typeOfExerciseId: Int
    let muscleGroupInExercise: [MuscleGroupCoefficient]
    let isGlobal: Bool
}
