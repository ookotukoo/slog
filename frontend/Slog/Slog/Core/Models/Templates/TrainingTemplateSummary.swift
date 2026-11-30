import Foundation

/// `TrainingTemplateAllNameSchema` — элемент краткого списка `GET /user/trainingtemplates/`.
nonisolated struct TrainingTemplateSummary: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let name: String
}
