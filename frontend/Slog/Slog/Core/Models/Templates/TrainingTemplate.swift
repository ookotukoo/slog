import Foundation

/// `TrainingTemplateOutSchema` — шаблон тренировки с упражнениями.
nonisolated struct TrainingTemplate: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let name: String
    let userId: Int
    let details: [TemplateExercise]
}
