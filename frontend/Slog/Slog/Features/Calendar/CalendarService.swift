import Foundation

nonisolated protocol CalendarService: Sendable {
    /// `GET /calendar/?date_from=&date_to=` — границы включительно, пустой период → `[]`
    /// (не 404, контракт п. 3.2, 20a).
    func fetchTrainings(from: Date, to: Date) async throws -> [Training]
}

nonisolated struct LiveCalendarService: CalendarService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func fetchTrainings(from: Date, to: Date) async throws -> [Training] {
        try await client.send(Self.trainingsRequest(from: from, to: to))
    }

    static func trainingsRequest(from: Date, to: Date) -> Request<[Training]> {
        Request(.get, "/calendar/", query: [
            URLQueryItem(name: "date_from", value: JSONCoding.string(from: from, format: .day)),
            URLQueryItem(name: "date_to", value: JSONCoding.string(from: to, format: .day))
        ])
    }
}
