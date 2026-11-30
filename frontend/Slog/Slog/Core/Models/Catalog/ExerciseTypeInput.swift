import Foundation

/// `TypeOfExercisesInSchema` — тело `POST /typeofexercise/add/` (только admin).
nonisolated struct ExerciseTypeInput: Codable, Sendable, Equatable {
    let name: String
}
