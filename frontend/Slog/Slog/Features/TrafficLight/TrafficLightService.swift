import Foundation

nonisolated protocol TrafficLightService: Sendable {
    /// `GET /analytics/acwr/` — голое число без параметров (контракт п. 26).
    /// `404` (нет тренировок за месяц), `null` и `0` → `TrafficLightData.noData`, не ошибка.
    func fetchTrafficLight() async throws -> TrafficLightData
}

nonisolated struct LiveTrafficLightService: TrafficLightService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func fetchTrafficLight() async throws -> TrafficLightData {
        do {
            return TrafficLightData(ratio: try await client.send(Self.acwrRequest))
        } catch AppError.notFound {
            return .noData
        }
    }

    static let acwrRequest = Request<Double?>(.get, "/analytics/acwr/")
}
