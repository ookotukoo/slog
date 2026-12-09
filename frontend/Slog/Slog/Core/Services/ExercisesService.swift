import Foundation

nonisolated protocol ExercisesService: Sendable {
    /// `GET /exercise/all/` — свои и глобальные; 404 «нет упражнений» → `[]` (контракт п. 3.2, 15).
    func list() async throws -> [Exercise]
    /// `POST /exercise/add/` (контракт п. 3.2, 14).
    func create(_ input: ExerciseInput) async throws -> Exercise
    /// `PUT /exercise/{id}/` — тело полный `ExercisesSchema`, не `ExercisesInSchema` (контракт п. 3.2, 16a).
    func update(_ exercise: Exercise) async throws -> Exercise
    /// `DELETE /exercise/{id}/` (контракт п. 3.2, 16b).
    func delete(id: Int) async throws
}

nonisolated struct LiveExercisesService: ExercisesService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func list() async throws -> [Exercise] {
        do {
            return try await client.send(Self.listRequest)
        } catch AppError.notFound {
            return []
        }
    }

    func create(_ input: ExerciseInput) async throws -> Exercise {
        try await client.send(Self.createRequest(input))
    }

    func update(_ exercise: Exercise) async throws -> Exercise {
        try await client.send(Self.updateRequest(exercise))
    }

    func delete(id: Int) async throws {
        _ = try await client.send(Self.deleteRequest(id: id))
    }

    static let listRequest = Request<[Exercise]>(.get, "/exercise/all/")

    static func createRequest(_ input: ExerciseInput) -> Request<Exercise> {
        Request(.post, "/exercise/add/", body: .json(input))
    }

    static func updateRequest(_ exercise: Exercise) -> Request<Exercise> {
        Request(.put, "/exercise/\(exercise.id)/", body: .json(exercise))
    }

    static func deleteRequest(id: Int) -> Request<Exercise> {
        Request(.delete, "/exercise/\(id)/")
    }
}
