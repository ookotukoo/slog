import Foundation

/// Справочники для формы упражнения и фильтра: типы упражнений и группы мышц.
nonisolated protocol ExerciseCatalogService: Sendable {
    /// `GET /typeofexercise/all/`; 404 «пусто» → `[]` (контракт п. 5).
    func exerciseTypes() async throws -> [ExerciseType]
    /// `GET /musclegroup/all/`; 404 «пусто» → `[]` (контракт п. 5).
    func muscleGroups() async throws -> [MuscleGroup]
}

nonisolated struct LiveExerciseCatalogService: ExerciseCatalogService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func exerciseTypes() async throws -> [ExerciseType] {
        do {
            return try await client.send(Self.exerciseTypesRequest)
        } catch AppError.notFound {
            return []
        }
    }

    func muscleGroups() async throws -> [MuscleGroup] {
        do {
            return try await client.send(Self.muscleGroupsRequest)
        } catch AppError.notFound {
            return []
        }
    }

    static let exerciseTypesRequest = Request<[ExerciseType]>(.get, "/typeofexercise/all/")
    static let muscleGroupsRequest = Request<[MuscleGroup]>(.get, "/musclegroup/all/")
}
