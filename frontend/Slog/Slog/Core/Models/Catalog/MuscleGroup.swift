import Foundation

/// `MuscleGroupOutSchema` — группа мышц из справочника.
nonisolated struct MuscleGroup: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let name: String
}
