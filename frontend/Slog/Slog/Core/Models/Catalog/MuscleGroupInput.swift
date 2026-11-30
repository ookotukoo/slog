import Foundation

/// `MuscleGroupInSchema` — тело `POST /musclegroup/add/` (только admin).
nonisolated struct MuscleGroupInput: Codable, Sendable, Equatable {
    let name: String
}
