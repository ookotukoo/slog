import Foundation
import Testing
@testable import Slog

// MARK: - TrafficLightLevel.from(ratio:)

struct TrafficLightLevelTests {

    @Test(arguments: [
        (0.0, TrafficLightLevel.undertrained),
        (0.7, .undertrained),
        (0.79, .undertrained),
        (0.8, .optimal),
        (0.81, .optimal),
        (1.29, .optimal),
        (1.3, .caution),
        (1.49, .caution),
        (1.5, .highRisk),
        (2.0, .highRisk)
    ])
    func boundaries(ratio: Double, expected: TrafficLightLevel) {
        #expect(TrafficLightLevel.from(ratio: ratio) == expected)
    }

    @Test func thresholdsComeFromAppConfig() {
        #expect(TrafficLightLevel.from(ratio: AppConfig.acwrUndertrainedThreshold) == .optimal)
        #expect(TrafficLightLevel.from(ratio: AppConfig.acwrUndertrainedThreshold.nextDown) == .undertrained)
        #expect(TrafficLightLevel.from(ratio: AppConfig.acwrOptimalUpperThreshold) == .caution)
        #expect(TrafficLightLevel.from(ratio: AppConfig.acwrOptimalUpperThreshold.nextDown) == .optimal)
        #expect(TrafficLightLevel.from(ratio: AppConfig.acwrCautionUpperThreshold) == .highRisk)
        #expect(TrafficLightLevel.from(ratio: AppConfig.acwrCautionUpperThreshold.nextDown) == .caution)
    }

    @Test func everyLevelHasTexts() {
        for level in TrafficLightLevel.allCases {
            #expect(!level.title.isEmpty)
            #expect(!level.explanation.isEmpty)
            #expect(!level.recommendation.isEmpty)
        }
        #expect(TrafficLightLevel.highRisk.title == String(localized: "traffic_light.level.high_risk"))
        // Шаблон «от … до …» — из каталога по языку процесса, числа — по явной локали.
        #expect(TrafficLightLevel.optimal.range(locale: Locale(identifier: "ru_RU"))
                == String(localized: "traffic_light.range.between", defaultValue: "\("0,8") \("1,3")"))
        #expect(TrafficLightLevel.noData.range() == nil)
    }

    @Test func ratioFormatUsesRussianDecimal() {
        let ru = Locale(identifier: "ru_RU")
        #expect(TrafficLightFormat.ratio(1.42, locale: ru) == "1,42")
        #expect(TrafficLightFormat.ratio(1.3, locale: ru) == "1,3")
        #expect(TrafficLightFormat.ratio(1, locale: ru) == "1,0")
    }
}

// MARK: - Фикстуры

struct TrafficLightFixtureTests {

    @Test(arguments: [("1.3", 1.3), ("1.0", 1.0), ("2", 2.0)])
    func decodesBareNumber(json: String, expected: Double) throws {
        let ratio = try JSONCoding.makeDecoder().decode(Double?.self, from: Data(json.utf8))
        #expect(TrafficLightData(ratio: ratio) == TrafficLightData(ratio: expected))
    }

    @Test(arguments: ["0.0", "0", "null"])
    func zeroOrNullIsNoData(json: String) throws {
        let ratio = try JSONCoding.makeDecoder().decode(Double?.self, from: Data(json.utf8))
        let data = TrafficLightData(ratio: ratio)
        #expect(data == .noData)
        #expect(data.level == .noData)
    }

    @Test func levelIsComputedOnClient() {
        #expect(TrafficLightData(ratio: 1.4).level == .caution)
        #expect(TrafficLightData(ratio: 0.5).level == .undertrained)
    }
}

// MARK: - TrafficLightService (сеть)

// Обработчик URLProtocol глобальный, поэтому тесты сьюта не должны идти параллельно.
@Suite(.serialized)
struct TrafficLightServiceTests {

    @Test func fetchSendsPathWithoutQuery() async throws {
        let recorder = TrafficLightRequestRecorder()
        TrafficLightStubURLProtocol.setHandler { request in
            recorder.record(request)
            return (200, "1.4")
        }

        let data = try await LiveTrafficLightService(client: TrafficLightStubURLProtocol.makeClient()).fetchTrafficLight()

        let request = try #require(recorder.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/analytics/acwr/")
        #expect(request.query == nil)
        #expect(data.ratio == 1.4)
        #expect(data.level == .caution)
    }

    @Test(arguments: [
        (200, "0.0"),
        (200, "null"),
        (404, #"{"detail": "У вас не было тренировок за последний месяц."}"#)
    ])
    func noDataIsNotError(status: Int, body: String) async throws {
        TrafficLightStubURLProtocol.setHandler { _ in (status, body) }

        let data = try await LiveTrafficLightService(client: TrafficLightStubURLProtocol.makeClient()).fetchTrafficLight()

        #expect(data == .noData)
    }

    @Test func httpErrorsMapToAppError() async {
        let service = LiveTrafficLightService(client: TrafficLightStubURLProtocol.makeClient())

        TrafficLightStubURLProtocol.setHandler { _ in (500, "Internal Server Error") }
        await #expect(throws: AppError.server("")) { try await service.fetchTrafficLight() }

        TrafficLightStubURLProtocol.setHandler { _ in (403, #"{"detail": "Нет доступа"}"#) }
        await #expect(throws: AppError.server("Нет доступа")) { try await service.fetchTrafficLight() }

        TrafficLightStubURLProtocol.setHandler { _ in (200, #"{"ratio": 1.2}"#) }
        await #expect(throws: AppError.decoding) { try await service.fetchTrafficLight() }
    }
}

// MARK: - TrafficLightVM

@MainActor
struct TrafficLightVMTests {

    @Test func loadGivesLoaded() async {
        let vm = TrafficLightVM(
            service: StubTrafficLightService([.success(TrafficLightData(ratio: 1.42))]),
            locale: Locale(identifier: "ru_RU")
        )

        await vm.load()

        #expect(vm.state == .loaded(TrafficLightData(ratio: 1.42)))
        #expect(vm.level == .caution)
        #expect(vm.ratioText == "1,42")
    }

    @Test func noDataGivesEmpty() async {
        let vm = TrafficLightVM(service: StubTrafficLightService([.success(.noData)]))

        await vm.load()

        #expect(vm.state == .empty)
        #expect(vm.level == .noData)
        #expect(vm.ratioText == "—")
    }

    @Test func errorThenRetryLoads() async {
        let vm = TrafficLightVM(service: StubTrafficLightService([.failure(.network), .success(TrafficLightData(ratio: 1.0))]))

        await vm.load()
        #expect(vm.state == .error(.network))
        #expect(vm.level == .noData)

        await vm.retry()
        #expect(vm.state == .loaded(TrafficLightData(ratio: 1.0)))
        #expect(vm.level == .optimal)
    }

    @Test func refreshUpdatesData() async {
        let vm = TrafficLightVM(service: StubTrafficLightService([
            .success(TrafficLightData(ratio: 1.0)),
            .success(TrafficLightData(ratio: 1.6))
        ]))
        await vm.load()

        await vm.refresh()

        #expect(vm.level == .highRisk)
    }

    @Test func refreshFailureKeepsData() async {
        let vm = TrafficLightVM(service: StubTrafficLightService([.success(TrafficLightData(ratio: 1.0)), .failure(.network)]))
        await vm.load()

        await vm.refresh()

        #expect(vm.state == .loaded(TrafficLightData(ratio: 1.0)))
    }

    @Test func refreshAfterErrorDoesFullLoad() async {
        let vm = TrafficLightVM(service: StubTrafficLightService([.failure(.server("")), .success(TrafficLightData(ratio: 0.6))]))
        await vm.load()

        await vm.refresh()

        #expect(vm.level == .undertrained)
    }
}

// MARK: - Баннер

@MainActor
struct TrafficLightBannerTests {

    @Test func shownForLiveTrainingWithLevel() async {
        let vm = TrafficLightVM(service: StubTrafficLightService([.success(TrafficLightData(ratio: 1.2))]))
        await vm.load()

        #expect(vm.showsBanner(isLiveTraining: true))
        #expect(!vm.showsBanner(isLiveTraining: false))
    }

    @Test func hiddenWithoutData() async {
        let vm = TrafficLightVM(service: StubTrafficLightService([.success(.noData)]))
        await vm.load()

        #expect(!vm.showsBanner(isLiveTraining: true))
    }

    @Test func hiddenOnError() async {
        let vm = TrafficLightVM(service: StubTrafficLightService([.failure(.server(""))]))
        await vm.load()

        #expect(!vm.showsBanner(isLiveTraining: true))
    }

    @Test func hiddenBeforeLoad() {
        let vm = TrafficLightVM(service: StubTrafficLightService([]))

        #expect(!vm.showsBanner(isLiveTraining: true))
    }

    @Test func liveOnlyForTodayCreate() {
        let now = Date()
        let today = ActiveTrainingVM(trainingDate: now, service: NoopTrainingService(), now: { now })
        let pastDate = ActiveTrainingVM(
            trainingDate: AppCalendar.current.date(byAdding: .day, value: -2, to: now)!,
            service: NoopTrainingService(),
            now: { now }
        )

        #expect(TrafficLightVM.isLiveTraining(mode: today.mode, startTime: today.startTime))
        #expect(!TrafficLightVM.isLiveTraining(mode: pastDate.mode, startTime: pastDate.startTime))
    }

    @Test func editModeIsNeverLive() {
        // Даже если бы таймер шёл, редактирование — не текущая тренировка.
        #expect(!TrafficLightVM.isLiveTraining(mode: .edit(trainingId: 1), startTime: Date()))
        #expect(!TrafficLightVM.isLiveTraining(mode: .edit(trainingId: 1), startTime: nil))
    }
}

// MARK: - Helpers

private actor StubTrafficLightService: TrafficLightService {
    private var results: [Result<TrafficLightData, AppError>]

    init(_ results: [Result<TrafficLightData, AppError>]) {
        self.results = results
    }

    func fetchTrafficLight() async throws -> TrafficLightData {
        guard !results.isEmpty else { throw AppError.unknown }
        return try results.removeFirst().get()
    }
}

private struct NoopTrainingService: TrainingService {
    func create(_ input: TrainingInput, date: Date) async throws -> Training { throw AppError.unknown }
    func update(_ training: Training) async throws -> Training { throw AppError.unknown }
}

private final class TrafficLightRequestRecorder: @unchecked Sendable {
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

private final class TrafficLightStubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (Int, String)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?

    static func setHandler(_ newHandler: @escaping Handler) {
        lock.withLock { handler = newHandler }
    }

    static func makeClient() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TrafficLightStubURLProtocol.self]
        return APIClient(
            config: AppConfig(baseURL: URL(string: "http://test.local:8000")!),
            session: URLSession(configuration: configuration),
            tokenStorage: TrafficLightTokenStorage()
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

private struct TrafficLightTokenStorage: TokenStoring {
    func accessToken() async -> String? { "access" }
    func refreshToken() async -> String? { nil }
    func save(_ tokens: AuthTokens) async throws {}
    func login() async -> String? { nil }
    func saveLogin(_ login: String?) async throws {}
    func clear() async throws {}
}
