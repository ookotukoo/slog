import Foundation

/// `TrainingTemplateInSchema` — тело `POST /trainingtemplate/add/` и `PUT /trainingtemplate/{id}/`.
nonisolated struct TrainingTemplateInput: Codable, Sendable, Equatable {
    let name: String
    let details: [TemplateExercise]
}
