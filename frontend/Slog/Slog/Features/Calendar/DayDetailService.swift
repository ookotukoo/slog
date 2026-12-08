import Foundation

nonisolated protocol DayDetailService: Sendable {
    /// `GET /calendar/{date}/` — тренировки за день; 404 «нет тренировок» → `[]` (контракт п. 3.2, 22).
    func fetchTrainings(for date: Date) async throws -> [Training]
    /// `DELETE /calendar/{date}/{id}` — дата нужна в пути (контракт п. 3.2, 24).
    func deleteTraining(id: Int, on date: Date) async throws
    /// `GET /exercise/all/` — только ради названий упражнений; 404 → `[]` (контракт п. 3.2, 15).
    func fetchExercises() async throws -> [Exercise]
}

nonisolated struct LiveDayDetailService: DayDetailService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func fetchTrainings(for date: Date) async throws -> [Training] {
        do {
            return try await client.send(Self.trainingsRequest(for: date))
        } catch AppError.notFound {
            return []
        }
    }

    func deleteTraining(id: Int, on date: Date) async throws {
        _ = try await client.send(Self.deleteRequest(id: id, on: date))
    }

    func fetchExercises() async throws -> [Exercise] {
        do {
            return try await client.send(Self.exercisesRequest)
        } catch AppError.notFound {
            return []
        }
    }

    static func trainingsRequest(for date: Date) -> Request<[Training]> {
        Request(.get, "/calendar/\(JSONCoding.string(from: date, format: .day))/")
    }

    // Без завершающего слэша — так в контракте, иначе FastAPI ответит 307.
    static func deleteRequest(id: Int, on date: Date) -> Request<Training> {
        Request(.delete, "/calendar/\(JSONCoding.string(from: date, format: .day))/\(id)")
    }

    static let exercisesRequest = Request<[Exercise]>(.get, "/exercise/all/")
}
