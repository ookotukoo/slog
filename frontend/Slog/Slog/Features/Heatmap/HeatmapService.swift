import Foundation

nonisolated protocol HeatmapService: Sendable {
    /// `GET /analytics/musclemap/` — период (сегодня − 7 … сегодня) зашит на сервере, параметров нет.
    /// Группы без нагрузки не возвращаются; нет тренировок → `[]` (контракт п. 3.2, 25).
    func fetchMuscleGroupLoad() async throws -> [MuscleGroupLoad]
}

nonisolated struct LiveHeatmapService: HeatmapService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func fetchMuscleGroupLoad() async throws -> [MuscleGroupLoad] {
        try await client.send(Self.muscleMapRequest)
    }

    static let muscleMapRequest = Request<[MuscleGroupLoad]>(.get, "/analytics/musclemap/")
}
