import Foundation

/// `ExercisesInSchema` — тело `POST /exercise/add/`.
nonisolated struct ExerciseInput: Codable, Sendable, Equatable {
    let name: String
    let typeOfExerciseId: Int
    let muscleGroupInExercise: [MuscleGroupCoefficient]
}
