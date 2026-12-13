import Foundation
import Testing
@testable import Slog

// MARK: - colorLevel

struct HeatmapColorLevelTests {

    @Test(arguments: [
        (0.0, HeatmapColorLevel.minimal),
        (4.9, .minimal),
        (5.0, .light),
        (9.9, .light),
        (10.0, .medium),
        (19.9, .medium),
        (20.0, .high),
        (100.0, .high)
    ])
    func boundaries(load: Double, expected: HeatmapColorLevel) {
        #expect(HeatmapVM.colorLevel(for: load) == expected)
    }

    @Test func thresholdsComeFromAppConfig() {
        #expect(HeatmapVM.colorLevel(for: Double(AppConfig.heatmapLightThreshold)) == .light)
        #expect(HeatmapVM.colorLevel(for: Double(AppConfig.heatmapMediumThreshold)) == .medium)
        #expect(HeatmapVM.colorLevel(for: Double(AppConfig.heatmapHighThreshold)) == .high)
        #expect(HeatmapVM.colorLevel(for: Double(AppConfig.heatmapLightThreshold).nextDown) == .minimal)
    }

    @Test func loadFormatUsesRussianDecimal() {
        #expect(HeatmapFormat.load(1.5, locale: Locale(identifier: "ru_RU")) == "1,5")
        #expect(HeatmapFormat.load(24, locale: Locale(identifier: "ru_RU")) == "24")
    }
}

// MARK: - Фикстуры

struct HeatmapFixtureTests {

    @Test func decodesOnlyUsedGroupsFromContract() throws {
        let groups = try JSONCoding.makeDecoder().decode([MuscleGroupLoad].self, from: Data(HeatmapJSON.muscleMap.utf8))

        // Контракт: группы без нагрузки в ответе отсутствуют — в фикстуре только использованные.
        #expect(groups == [
            MuscleGroupLoad(id: 5, name: "Трицепс", coefficient: 1.5),
            MuscleGroupLoad(id: 1, name: "Грудь", coefficient: 24)
        ])
        #expect(groups.allSatisfy { $0.coefficient > 0 })
    }

    @Test func coefficientAboveOneIsAccepted() throws {
        let json = #"[{"id": 3, "name": "Спина", "coefficient": 37.25}]"#
        let groups = try JSONCoding.makeDecoder().decode([MuscleGroupLoad].self, from: Data(json.utf8))

        #expect(groups.first?.coefficient == 37.25)
    }
}

// MARK: - HeatmapService (сеть)

// Обработчик URLProtocol глобальный, поэтому тесты сьюта не должны идти параллельно.
@Suite(.serialized)
struct HeatmapServiceTests {

    @Test func fetchSendsPathWithoutQuery() async throws {
        let recorder = HeatmapRequestRecorder()
        HeatmapStubURLProtocol.setHandler { request in
            recorder.record(request)
            return (200, HeatmapJSON.muscleMap)
        }

        let groups = try await LiveHeatmapService(client: HeatmapStubURLProtocol.makeClient()).fetchMuscleGroupLoad()

        let request = try #require(recorder.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/analytics/musclemap/")
        #expect(request.query == nil)
        #expect(groups.map(\.id) == [5, 1])
    }

    @Test func emptyArrayIsEmptyNotError() async throws {
        HeatmapStubURLProtocol.setHandler { _ in (200, "[]") }

        let groups = try await LiveHeatmapService(client: HeatmapStubURLProtocol.makeClient()).fetchMuscleGroupLoad()

        #expect(groups.isEmpty)
    }

    @Test func httpErrorsMapToAppError() async {
        let service = LiveHeatmapService(client: HeatmapStubURLProtocol.makeClient())

        HeatmapStubURLProtocol.setHandler { _ in (500, "Internal Server Error") }
        await #expect(throws: AppError.self) { try await service.fetchMuscleGroupLoad() }

        HeatmapStubURLProtocol.setHandler { _ in (403, #"{"detail": "Нет доступа"}"#) }
        await #expect(throws: AppError.server("Нет доступа")) { try await service.fetchMuscleGroupLoad() }

        HeatmapStubURLProtocol.setHandler { _ in (200, #"[{"id": 1, "name": "Грудь"}]"#) }
        await #expect(throws: AppError.decoding) { try await service.fetchMuscleGroupLoad() }
    }
}

// MARK: - HeatmapVM

@MainActor
struct HeatmapVMTests {
    private static let groups = [
        MuscleGroupLoad(id: 5, name: "Трицепс", coefficient: 7.5),
        MuscleGroupLoad(id: 1, name: "Грудь", coefficient: 24),
        MuscleGroupLoad(id: 3, name: "Спина", coefficient: 12)
    ]

    @Test func loadGivesLoadedSortedByLoadDescending() async {
        let service = StubHeatmapService([.success(Self.groups)])
        let vm = HeatmapVM(service: service)

        await vm.load()

        #expect(vm.state == .loaded([Self.groups[1], Self.groups[2], Self.groups[0]]))
        #expect(await service.callCount == 1)
    }

    @Test func equalLoadIsSortedByName() async {
        let tied = [
            MuscleGroupLoad(id: 2, name: "Спина", coefficient: 6),
            MuscleGroupLoad(id: 1, name: "Бицепс", coefficient: 6)
        ]
        let vm = HeatmapVM(service: StubHeatmapService([.success(tied)]), locale: Locale(identifier: "ru_RU"))

        await vm.load()

        #expect(vm.state == .loaded([tied[1], tied[0]]))
    }

    @Test func emptyResponseGivesEmptyState() async {
        let vm = HeatmapVM(service: StubHeatmapService([.success([])]))

        await vm.load()

        #expect(vm.state == .empty)
    }

    @Test func errorThenRetryLoads() async {
        let service = StubHeatmapService([.failure(.network), .success(Self.groups)])
        let vm = HeatmapVM(service: service)

        await vm.load()
        #expect(vm.state == .error(.network))

        await vm.retry()
        guard case .loaded(let groups) = vm.state else {
            Issue.record("ожидали loaded после retry, получили \(vm.state)")
            return
        }
        #expect(groups.count == 3)
        #expect(await service.callCount == 2)
    }

    @Test func refreshUpdatesData() async {
        let updated = [MuscleGroupLoad(id: 1, name: "Грудь", coefficient: 30)]
        let vm = HeatmapVM(service: StubHeatmapService([.success(Self.groups), .success(updated)]))
        await vm.load()

        await vm.refresh()

        #expect(vm.state == .loaded(updated))
    }

    @Test func refreshFailureKeepsData() async {
        let vm = HeatmapVM(service: StubHeatmapService([.success(Self.groups), .failure(.network)]))
        await vm.load()
        let before = vm.state

        await vm.refresh()

        #expect(vm.state == before)
    }

    @Test func refreshAfterErrorDoesFullLoad() async {
        let vm = HeatmapVM(service: StubHeatmapService([.failure(.server("")), .success(Self.groups)]))
        await vm.load()

        await vm.refresh()

        guard case .loaded = vm.state else {
            Issue.record("ожидали loaded, получили \(vm.state)")
            return
        }
    }
}

// MARK: - Helpers

private enum HeatmapJSON {
    /// `[MuscleGroupCoefSchemaForMuscleMap]` (контракт п. 4.2): только группы с нагрузкой, порядок не гарантирован.
    static let muscleMap = """
    [{"id": 5, "name": "Трицепс", "coefficient": 1.5},
     {"id": 1, "name": "Грудь", "coefficient": 24}]
    """
}

private actor StubHeatmapService: HeatmapService {
    private var results: [Result<[MuscleGroupLoad], AppError>]
    private(set) var callCount = 0

    init(_ results: [Result<[MuscleGroupLoad], AppError>]) {
        self.results = results
    }

    func fetchMuscleGroupLoad() async throws -> [MuscleGroupLoad] {
        callCount += 1
        guard !results.isEmpty else { throw AppError.unknown }
        return try results.removeFirst().get()
    }
}

private final class HeatmapRequestRecorder: @unchecked Sendable {
    struct Recorded {
        let method: String?
        let path: String?
        let query: String?
    }

    private let lock = NSLock()
    private var storage: [Recorded] = []

    var requests: [Recorded] { lock.withLock { storage } }

    func record(_ request: URLRequest) {
        let recorded = Recorded(
            method: request.httpMethod,
            // `URL.path` отрезает завершающий `/`, а именно его и нужно проверить (иначе FastAPI ответит 307).
            path: request.url?.path(percentEncoded: false),
            query: request.url?.query()
        )
        lock.withLock { storage.append(recorded) }
    }
}

/// Сетевая заглушка: проверяем live-сервис целиком — путь, отсутствие query, декодинг, маппинг ошибок.
private final class HeatmapStubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (Int, String)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?

    static func setHandler(_ newHandler: @escaping Handler) {
        lock.withLock { handler = newHandler }
    }

    static func makeClient() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HeatmapStubURLProtocol.self]
        return APIClient(
            config: AppConfig(baseURL: URL(string: "http://test.local:8000")!),
            session: URLSession(configuration: configuration),
            tokenStorage: HeatmapTokenStorage()
        )
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.lock.withLock({ Self.handler }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        let (status, body) = handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private struct HeatmapTokenStorage: TokenStoring {
    func accessToken() async -> String? { "access" }
    func refreshToken() async -> String? { nil }
    func save(_ tokens: AuthTokens) async throws {}
    func login() async -> String? { nil }
    func saveLogin(_ login: String?) async throws {}
    func clear() async throws {}
}
