import Foundation

/// `ExerciseTemplateSchema` — упражнение в шаблоне (элемент `TrainingTemplate.details`).
nonisolated struct TemplateExercise: Codable, Sendable, Equatable {
    let exerciseId: Int
    let sets: [ExerciseSet]
}
