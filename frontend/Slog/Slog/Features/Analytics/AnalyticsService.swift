import Foundation

/// Ответы потребляются как есть: бэкенд сам суммирует session_load по дню и сортирует оба ряда по дате ASC.
nonisolated protocol AnalyticsService: Sendable {
    /// `GET /analytics/e1rm/?exercise_id=&date_from=&date_to=` — границы включительно, нет данных → `[]`
    /// (контракт п. 3.2, 25a).
    func fetchE1RM(exerciseId: Int, from: Date, to: Date) async throws -> [E1RMRecord]
    /// `GET /analytics/session_load/?date_from=&date_to=` — одна запись на день, нет тренировок → `[]`
    /// (контракт п. 3.2, 26a).
    func fetchSessionLoad(from: Date, to: Date) async throws -> [SessionLoadRecord]
}

nonisolated struct LiveAnalyticsService: AnalyticsService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func fetchE1RM(exerciseId: Int, from: Date, to: Date) async throws -> [E1RMRecord] {
        try await client.send(Self.e1rmRequest(exerciseId: exerciseId, from: from, to: to))
    }

    func fetchSessionLoad(from: Date, to: Date) async throws -> [SessionLoadRecord] {
        try await client.send(Self.sessionLoadRequest(from: from, to: to))
    }

    static func e1rmRequest(exerciseId: Int, from: Date, to: Date) -> Request<[E1RMRecord]> {
        Request(.get, "/analytics/e1rm/", query: [URLQueryItem(name: "exercise_id", value: String(exerciseId))] + periodQuery(from: from, to: to))
    }

    static func sessionLoadRequest(from: Date, to: Date) -> Request<[SessionLoadRecord]> {
        Request(.get, "/analytics/session_load/", query: periodQuery(from: from, to: to))
    }

    private static func periodQuery(from: Date, to: Date) -> [URLQueryItem] {
        [
            URLQueryItem(name: "date_from", value: JSONCoding.string(from: from, format: .day)),
            URLQueryItem(name: "date_to", value: JSONCoding.string(from: to, format: .day))
        ]
    }
}
