import Foundation

nonisolated protocol TrainingService: Sendable {
    /// `POST /calendar/{date}/` — дата только в пути, в теле её нет (контракт п. 3.2, 21).
    func create(_ input: TrainingInput, date: Date) async throws -> Training
}

nonisolated struct LiveTrainingService: TrainingService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func create(_ input: TrainingInput, date: Date) async throws -> Training {
        try await client.send(Self.createRequest(input, date: date)).training
    }

    // Ответ — CalendarOutWithProgressSchema; progress в Task 9 не показываем.
    static func createRequest(_ input: TrainingInput, date: Date) -> Request<TrainingWithProgress> {
        Request(.post, "/calendar/\(JSONCoding.string(from: date, format: .day))/", body: .json(input))
    }
}
