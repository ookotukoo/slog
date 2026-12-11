import Foundation

nonisolated protocol TrainingService: Sendable {
    /// `POST /calendar/{date}/` — дата только в пути, в теле её нет (контракт п. 3.2, 21).
    func create(_ input: TrainingInput, date: Date) async throws -> Training
    /// `PUT /calendar/{date}/{id}` — тело `CalendarOutSchema`, ответ `CalendarOutWithProgressSchema` (контракт п. 3.2, 23).
    func update(_ training: Training) async throws -> Training
}

nonisolated struct LiveTrainingService: TrainingService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func create(_ input: TrainingInput, date: Date) async throws -> Training {
        try await client.send(Self.createRequest(input, date: date)).training
    }

    func update(_ training: Training) async throws -> Training {
        try await client.send(Self.updateRequest(training)).training
    }

    // Ответ — CalendarOutWithProgressSchema; progress пока не показываем.
    static func createRequest(_ input: TrainingInput, date: Date) -> Request<TrainingWithProgress> {
        Request(.post, "/calendar/\(JSONCoding.string(from: date, format: .day))/", body: .json(input))
    }

    // Без завершающего слэша — так в контракте, иначе FastAPI ответит 307.
    static func updateRequest(_ training: Training) -> Request<TrainingWithProgress> {
        Request(
            .put,
            "/calendar/\(JSONCoding.string(from: training.date, format: .day))/\(training.id)",
            body: .json(training)
        )
    }
}
