import Foundation
import Testing
@testable import Slog

// MARK: - TrendAnalyzer

struct TrendAnalyzerTests {

    @Test func regressionOnKnownPoints() throws {
        let result = try #require(TrendAnalyzer.regression(x: [0, 7, 14], y: [100, 105, 110]))

        #expect(abs(result.slope - 10.0 / 14.0) < 1e-12)
        #expect(abs(result.intercept - 100) < 1e-9)
        #expect(abs(result.rSquared - 1.0) < 1e-12)
    }

    @Test func normalizationIsSlopeOverMeanPerWeekInPercent() {
        // slope 10/14 кг/день, среднее 105 → (10/14)/105 × 7 × 100 ≈ 0,476 %/нед.
        let pct = TrendAnalyzer.slopePctPerWeek(slope: 10.0 / 14.0, mean: 105)
        #expect(abs(pct - (10.0 / 14.0) / 105 * 700) < 1e-12)
        #expect(abs(TrendAnalyzer.slopePctPerWeek(slope: 2, mean: 100) - 14) < 1e-12)
    }

    @Test func meanZeroGivesZeroSlopePct() {
        #expect(TrendAnalyzer.slopePctPerWeek(slope: 5, mean: 0) == 0)
    }

    @Test func noisySeriesHasPartialRSquared() throws {
        let x: [Double] = [0, 1, 2, 3, 4]
        let y: [Double] = [1, 3, 2, 5, 4]
        let result = try #require(TrendAnalyzer.regression(x: x, y: y))

        // Σ(x−x̄)(y−ȳ) = 8, Σ(x−x̄)² = 10 → slope 0,8; SS_tot = 10, SS_res = 3,6 → R² = 0,64.
        #expect(abs(result.slope - 0.8) < 1e-12)
        #expect(abs(result.intercept - 1.4) < 1e-12)
        #expect(abs(result.rSquared - 0.64) < 1e-12)
    }

    @Test func fewerThanTwoPointsGivesNil() {
        #expect(TrendAnalyzer.regression(x: [], y: []) == nil)
        #expect(TrendAnalyzer.regression(x: [3], y: [100]) == nil)
    }

    @Test func twoPointsGiveExactLine() throws {
        let result = try #require(TrendAnalyzer.regression(x: [0, 10], y: [50, 60]))
        #expect(abs(result.slope - 1) < 1e-12)
        #expect(abs(result.rSquared - 1) < 1e-12)
    }

    @Test func identicalXGivesNil() {
        #expect(TrendAnalyzer.regression(x: [5, 5, 5], y: [100, 110, 120]) == nil)
    }

    @Test func trendUsesDaysFromPeriodStartAndOnlyActualPoints() throws {
        let start = day(2026, 11, 15)
        let points = [
            AnalyticsPoint(date: day(2026, 11, 15), value: 100),
            AnalyticsPoint(date: day(2026, 11, 22), value: 105),
            AnalyticsPoint(date: day(2026, 11, 29), value: 110)
        ]

        let trend = try #require(TrendAnalyzer.trend(of: points, periodStart: start, calendar: gregorian))

        #expect(trend.pointCount == 3)
        #expect(abs(trend.regression.slope - 10.0 / 14.0) < 1e-12)
        #expect(abs(trend.slopePctPerWeek - (10.0 / 14.0) / 105 * 700) < 1e-12)
    }
}

// MARK: - PlateauDetector

struct PlateauDetectorTests {
    private let detector = PlateauDetector()

    private func detect(e1rm: Double?, r2: Double? = 0.9, load: Double?, count: Int = 6) -> TrendStatus {
        detector.detect(e1rmSlopePctPerWeek: e1rm, e1rmRSquared: r2, loadSlopePctPerWeek: load, e1rmPointCount: count)
    }

    @Test func thresholdsComeFromAppConfig() {
        #expect(detector.e1rmThresholdPctPerWeek == AppConfig.plateauE1RMThresholdPctPerWeek)
        #expect(detector.loadThresholdPctPerWeek == AppConfig.plateauLoadThresholdPctPerWeek)
        #expect(detector.minDataPoints == AppConfig.minDataPointsForTrend)
        #expect(detector.minRSquared == AppConfig.minRSquaredForTrend)
    }

    @Test func progressAboveThreshold() {
        #expect(detect(e1rm: 0.8, load: 5) == .progress)
        #expect(detect(e1rm: 0.51, load: nil) == .progress)
    }

    @Test func regressBelowNegativeThreshold() {
        #expect(detect(e1rm: -0.8, load: 5) == .regress)
        #expect(detect(e1rm: -0.51, load: nil) == .regress)
    }

    @Test func plateauWhenE1RMFlatAndLoadGrows() {
        #expect(detect(e1rm: 0.2, load: 1.5) == .plateau)
    }

    @Test func stagnationWhenE1RMFlatAndLoadFlatOrFalling() {
        #expect(detect(e1rm: 0.2, load: 0.5) == .stagnation)
        #expect(detect(e1rm: -0.2, load: -3) == .stagnation)
    }

    @Test func e1rmBoundaryIsInsideFlatZone() {
        #expect(detect(e1rm: 0.5, load: 0) == .stagnation)
        #expect(detect(e1rm: -0.5, load: 0) == .stagnation)
        #expect(detect(e1rm: 0.5, load: 2) == .plateau)
        #expect(detect(e1rm: -0.5, load: 2) == .plateau)
    }

    @Test func loadBoundaryIsNotPlateau() {
        #expect(detect(e1rm: 0, load: 1.0) == .stagnation)
        #expect(detect(e1rm: 0, load: 1.01) == .plateau)
        #expect(detect(e1rm: 0, load: -1.0) == .stagnation)
    }

    @Test func loadSlopeNilWithFlatE1RMIsStagnation() {
        #expect(detect(e1rm: 0.1, load: nil) == .stagnation)
    }

    @Test func lowRSquaredIsInsufficientData() {
        #expect(detect(e1rm: 3, r2: 0.19, load: 5) == .insufficientData)
        #expect(detect(e1rm: 3, r2: 0.2, load: 5) == .progress)
    }

    @Test func fewPointsIsInsufficientData() {
        #expect(detect(e1rm: 3, load: 5, count: 3) == .insufficientData)
        #expect(detect(e1rm: 3, load: 5, count: 4) == .progress)
    }

    @Test func missingSlopeOrRSquaredIsInsufficientData() {
        #expect(detect(e1rm: nil, load: 5) == .insufficientData)
        #expect(detect(e1rm: 3, r2: nil, load: 5) == .insufficientData)
    }

    @Test func bannerTextOnlyForDefiniteStatuses() {
        #expect(TrendStatus.progress.bannerMessage == String(localized: "analytics.banner.progress"))
        #expect(TrendStatus.plateau.bannerMessage == String(localized: "analytics.banner.plateau"))
        #expect(TrendStatus.stagnation.bannerMessage == String(localized: "analytics.banner.stagnation"))
        #expect(TrendStatus.regress.bannerMessage == String(localized: "analytics.banner.regress"))
        #expect(TrendStatus.insufficientData.bannerMessage == nil)
    }
}

// MARK: - AnalyticsFormat

struct AnalyticsFormatTests {

    // Суффикс «%/нед» берётся из каталога по языку процесса, поэтому сравниваем с ключом;
    // сам текст суффикса закреплён в LocalizationCatalogTests.
    private let ru = Locale(identifier: "ru_RU")

    private func pct(_ number: String) -> String {
        String(localized: "analytics.trend.pct_per_week", defaultValue: "\(number)")
    }

    @Test func trendSummaryUsesRussianDecimalAndSign() {
        #expect(AnalyticsFormat.trendSummary(e1rmSlope: 0.8, loadSlope: 1.5, locale: ru) == "e1RM: \(pct("+0,8")), session_load: \(pct("+1,5"))")
        #expect(AnalyticsFormat.trendSummary(e1rmSlope: -0.84, loadSlope: nil, locale: ru) == "e1RM: \(pct("-0,8")), session_load: —")
    }

    @Test func roundedZeroHasNoSign() {
        #expect(AnalyticsFormat.pctPerWeek(-0.04, locale: ru) == pct("0,0"))
        #expect(AnalyticsFormat.pctPerWeek(0.04, locale: ru) == pct("0,0"))
    }

    @Test func axisDayIsDayDotMonth() {
        #expect(AnalyticsFormat.axisDay(day(2026, 3, 7)) == "07.03")
    }
}

// MARK: - DualAxisScale

struct DualAxisScaleTests {

    @Test func roundTripsBothAxes() {
        let scale = DualAxisScale(e1rmValues: [100, 120], loadValues: [300, 4200])

        for value in [100.0, 110, 120] {
            #expect(abs(scale.e1rmValue(atPlot: scale.plotE1RM(value)) - value) < 1e-9)
        }
        for value in [300.0, 4200] {
            #expect(abs(scale.loadValue(atPlot: scale.plotLoad(value)) - value) < 1e-9)
        }
        #expect(scale.loadRange.lowerBound == 0)
        #expect((0...1).contains(scale.plotE1RM(100)) && (0...1).contains(scale.plotE1RM(120)))
        #expect((0...1).contains(scale.plotLoad(4200)))
    }

    @Test func singleValueAndEmptySeriesHaveNonDegenerateRange() {
        let scale = DualAxisScale(e1rmValues: [80], loadValues: [])
        #expect(scale.e1rmRange.upperBound > scale.e1rmRange.lowerBound)
        #expect(scale.loadRange.upperBound > scale.loadRange.lowerBound)
    }
}

// MARK: - Фикстуры

struct AnalyticsFixtureTests {

    @Test func decodesE1RMHistoryFromContract() throws {
        let records = try JSONCoding.makeDecoder().decode([E1RMRecord].self, from: Data(AnalyticsJSON.e1rm.utf8))

        #expect(records == [
            E1RMRecord(id: 88, date: day(2025, 1, 24), userId: 7, exerciseId: 12, e1rmDaily: 80),
            E1RMRecord(id: 90, date: day(2025, 1, 31), userId: 7, exerciseId: 12, e1rmDaily: 82.08)
        ])
    }

    @Test func decodesSessionLoadFromContractSchema() throws {
        let records = try JSONCoding.makeDecoder().decode([SessionLoadRecord].self, from: Data(AnalyticsJSON.sessionLoad.utf8))

        #expect(records == [
            SessionLoadRecord(date: day(2025, 1, 24), sessionLoad: 420),
            SessionLoadRecord(date: day(2025, 1, 31), sessionLoad: 3150)
        ])
    }
}

// MARK: - AnalyticsService (сеть)

// Обработчик URLProtocol глобальный, поэтому тесты сьюта не должны идти параллельно.
@Suite(.serialized)
struct AnalyticsServiceTests {

    @Test func fetchE1RMSendsPathAndPeriodQuery() async throws {
        let recorder = AnalyticsRequestRecorder()
        AnalyticsStubURLProtocol.setHandler { request in
            recorder.record(request)
            return (200, AnalyticsJSON.e1rm)
        }

        let records = try await LiveAnalyticsService(client: AnalyticsStubURLProtocol.makeClient())
            .fetchE1RM(exerciseId: 12, from: day(2026, 11, 15), to: day(2026, 12, 13))

        let request = try #require(recorder.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/analytics/e1rm/")
        #expect(request.query == ["exercise_id": "12", "date_from": "2026-11-15", "date_to": "2026-12-13"])
        #expect(records.map(\.e1rmDaily) == [80, 82.08])
    }

    @Test func fetchSessionLoadSendsPathAndPeriodQuery() async throws {
        let recorder = AnalyticsRequestRecorder()
        AnalyticsStubURLProtocol.setHandler { request in
            recorder.record(request)
            return (200, AnalyticsJSON.sessionLoad)
        }

        let records = try await LiveAnalyticsService(client: AnalyticsStubURLProtocol.makeClient())
            .fetchSessionLoad(from: day(2026, 11, 15), to: day(2026, 12, 13))

        let request = try #require(recorder.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/analytics/session_load/")
        #expect(request.query == ["date_from": "2026-11-15", "date_to": "2026-12-13"])
        #expect(records.map(\.sessionLoad) == [420, 3150])
    }

    @Test func emptyArraysAreEmptyNotErrors() async throws {
        AnalyticsStubURLProtocol.setHandler { _ in (200, "[]") }
        let service = LiveAnalyticsService(client: AnalyticsStubURLProtocol.makeClient())

        #expect(try await service.fetchSessionLoad(from: day(2026, 11, 15), to: day(2026, 12, 13)).isEmpty)
        #expect(try await service.fetchE1RM(exerciseId: 1, from: day(2026, 11, 15), to: day(2026, 12, 13)).isEmpty)
    }

    @Test func responseOrderIsKeptAsIs() async throws {
        // Нарочно не по возрастанию: клиент не пересортировывает, порядок — ответственность бэкенда.
        AnalyticsStubURLProtocol.setHandler { request in
            if request.url?.path(percentEncoded: false) == "/analytics/session_load/" {
                return (200, #"[{"date": "2026-12-10", "session_load": 500}, {"date": "2026-12-01", "session_load": 300}]"#)
            }
            return (200, #"""
            [{"id": 2, "date": "2026-12-10", "user_id": 1, "exercise_id": 1, "e1rm_daily": 90},
             {"id": 1, "date": "2026-12-01", "user_id": 1, "exercise_id": 1, "e1rm_daily": 85}]
            """#)
        }
        let service = LiveAnalyticsService(client: AnalyticsStubURLProtocol.makeClient())

        let loads = try await service.fetchSessionLoad(from: day(2026, 11, 15), to: day(2026, 12, 13))
        let e1rm = try await service.fetchE1RM(exerciseId: 1, from: day(2026, 11, 15), to: day(2026, 12, 13))

        #expect(loads.map(\.date) == [day(2026, 12, 10), day(2026, 12, 1)])
        #expect(e1rm.map(\.id) == [2, 1])
    }

    @Test func httpErrorsMapToAppError() async {
        let service = LiveAnalyticsService(client: AnalyticsStubURLProtocol.makeClient())

        AnalyticsStubURLProtocol.setHandler { _ in (422, #"{"detail": "date_from > date_to"}"#) }
        await #expect(throws: AppError.validation("date_from > date_to")) {
            try await service.fetchSessionLoad(from: day(2026, 12, 13), to: day(2026, 11, 15))
        }

        AnalyticsStubURLProtocol.setHandler { _ in (500, "Internal Server Error") }
        await #expect(throws: AppError.self) {
            try await service.fetchE1RM(exerciseId: 1, from: day(2026, 11, 15), to: day(2026, 12, 13))
        }

        AnalyticsStubURLProtocol.setHandler { _ in (200, #"[{"date": "bad", "session_load": 1}]"#) }
        await #expect(throws: AppError.decoding) {
            try await service.fetchSessionLoad(from: day(2026, 11, 15), to: day(2026, 12, 13))
        }
    }
}

// MARK: - AnalyticsVM

@MainActor
struct AnalyticsVMTests {
    private static let today = day(2026, 12, 13)
    private static let periodStart = day(2026, 11, 15)

    /// Рост e1RM ~2 %/нед с R² = 1 → progress.
    private static let growingE1RM = [
        E1RMRecord.fixture(id: 1, date: day(2026, 11, 15), value: 100),
        E1RMRecord.fixture(id: 2, date: day(2026, 11, 22), value: 102),
        E1RMRecord.fixture(id: 3, date: day(2026, 11, 29), value: 104),
        E1RMRecord.fixture(id: 4, date: day(2026, 12, 6), value: 106)
    ]
    private static let loads = [
        SessionLoadRecord(date: day(2026, 11, 16), sessionLoad: 3000),
        SessionLoadRecord(date: day(2026, 12, 1), sessionLoad: 3500)
    ]

    @Test func initialStateWithoutExerciseIsIdleAndLoadDoesNothing() async {
        let service = StubAnalyticsService()
        let vm = makeVM(service: service)

        await vm.load()

        #expect(vm.state == .idle)
        #expect(vm.selectedExerciseId == nil)
        #expect(await service.e1rmRequests.isEmpty)
    }

    @Test func selectExerciseLoadsBothSeriesForSamePeriod() async throws {
        let service = StubAnalyticsService(e1rm: [.success(Self.growingE1RM)], load: [.success(Self.loads)])
        let vm = makeVM(service: service)

        await vm.selectExercise(id: 12)

        guard case .loaded(let data) = vm.state else {
            Issue.record("ожидали loaded, получили \(vm.state)")
            return
        }
        #expect(data.e1rmPoints.map(\.value) == [100, 102, 104, 106])
        #expect(data.loadPoints.map(\.value) == [3000, 3500])
        #expect(data.trendStatus == .progress)
        #expect(abs(try #require(data.e1rmRSquared) - 1) < 1e-9)
        #expect(data.periodStart == Self.periodStart)
        #expect(data.periodEnd == Self.today)
        #expect(await service.e1rmRequests == [.init(exerciseId: 12, from: Self.periodStart, to: Self.today)])
        #expect(await service.loadRequests == [.init(exerciseId: nil, from: Self.periodStart, to: Self.today)])
        #expect(vm.shouldShowBanner)
        #expect(vm.bannerMessage == TrendStatus.progress.bannerMessage)
        #expect(vm.trendSummary?.hasPrefix("e1RM: +") == true)
    }

    @Test func pointsAreTakenInResponseOrderWithoutZeroFill() async {
        let loads = [
            SessionLoadRecord(date: day(2026, 12, 5), sessionLoad: 200),
            SessionLoadRecord(date: day(2026, 11, 20), sessionLoad: 100)
        ]
        let service = StubAnalyticsService(e1rm: [.success([])], load: [.success(loads)])
        let vm = makeVM(service: service)

        await vm.selectExercise(id: 1)

        guard case .loaded(let data) = vm.state else {
            Issue.record("ожидали loaded")
            return
        }
        #expect(data.loadPoints == [
            AnalyticsPoint(date: day(2026, 12, 5), value: 200),
            AnalyticsPoint(date: day(2026, 11, 20), value: 100)
        ])
    }

    @Test func bothSeriesEmptyGivesEmptyState() async {
        let vm = makeVM(service: StubAnalyticsService(e1rm: [.success([])], load: [.success([])]))

        await vm.selectExercise(id: 1)

        #expect(vm.state == .empty)
        #expect(!vm.shouldShowBanner)
    }

    @Test func insufficientDataIsLoadedWithoutBanner() async {
        let few = Array(Self.growingE1RM.prefix(3))
        let vm = makeVM(service: StubAnalyticsService(e1rm: [.success(few)], load: [.success(Self.loads)]))

        await vm.selectExercise(id: 1)

        guard case .loaded(let data) = vm.state else {
            Issue.record("ожидали loaded")
            return
        }
        #expect(data.trendStatus == .insufficientData)
        #expect(!vm.shouldShowBanner)
        #expect(vm.trendSummary == AnalyticsFormat.weakTrendText)
    }

    @Test func errorThenRetryLoads() async {
        let service = StubAnalyticsService(
            e1rm: [.failure(.network), .success(Self.growingE1RM)],
            load: [.success(Self.loads), .success(Self.loads)]
        )
        let vm = makeVM(service: service)

        await vm.selectExercise(id: 1)
        #expect(vm.state == .error(.network))

        await vm.retry()
        guard case .loaded = vm.state else {
            Issue.record("ожидали loaded после retry")
            return
        }
    }

    @Test func sessionLoadErrorAlsoFailsLoad() async {
        let service = StubAnalyticsService(e1rm: [.success(Self.growingE1RM)], load: [.failure(.server(""))])
        let vm = makeVM(service: service)

        await vm.selectExercise(id: 1)

        #expect(vm.state == .error(.server("")))
    }

    @Test func selectingAnotherExerciseResetsBanner() async {
        let service = StubAnalyticsService(
            e1rm: [.success(Self.growingE1RM), .success(Self.growingE1RM)],
            load: [.success(Self.loads), .success(Self.loads)]
        )
        let vm = makeVM(service: service)
        await vm.selectExercise(id: 1)
        vm.acknowledgeBanner()
        #expect(vm.bannerAcknowledged)
        #expect(!vm.shouldShowBanner)

        await vm.selectExercise(id: 2)

        #expect(!vm.bannerAcknowledged)
        #expect(vm.shouldShowBanner)
        #expect(vm.selectedExerciseId == 2)
        #expect(await service.e1rmRequests.map(\.exerciseId) == [1, 2])
    }

    @Test func refreshKeepsBannerAcknowledgedAndUpdatesData() async {
        let updated = Self.growingE1RM + [E1RMRecord.fixture(id: 5, date: day(2026, 12, 13), value: 108)]
        let service = StubAnalyticsService(
            e1rm: [.success(Self.growingE1RM), .success(updated)],
            load: [.success(Self.loads), .success(Self.loads)]
        )
        let vm = makeVM(service: service)
        await vm.selectExercise(id: 1)
        vm.acknowledgeBanner()

        await vm.refresh()

        #expect(vm.bannerAcknowledged)
        guard case .loaded(let data) = vm.state else {
            Issue.record("ожидали loaded")
            return
        }
        #expect(data.e1rmPoints.count == 5)
    }

    @Test func refreshFailureKeepsData() async {
        let service = StubAnalyticsService(
            e1rm: [.success(Self.growingE1RM), .failure(.network)],
            load: [.success(Self.loads), .success(Self.loads)]
        )
        let vm = makeVM(service: service)
        await vm.selectExercise(id: 1)
        let before = vm.state

        await vm.refresh()

        #expect(vm.state == before)
    }

    private func makeVM(service: StubAnalyticsService) -> AnalyticsVM {
        AnalyticsVM(service: service, calendar: gregorian, now: { Self.today.addingTimeInterval(15 * 3600) })
    }
}

// MARK: - Helpers

private enum AnalyticsJSON {
    /// `[E1RMSchema]` (контракт п. 4.5), та же фикстура, что в ModelsTests.
    static let e1rm = """
    [{"id": 88, "date": "2025-01-24", "user_id": 7, "exercise_id": 12, "e1rm_daily": 80},
     {"id": 90, "date": "2025-01-31", "user_id": 7, "exercise_id": 12, "e1rm_daily": 82.08}]
    """
    /// `CalendarSessionLoad` (контракт п. 4.5): `session_load` — int, сумма за день.
    static let sessionLoad = """
    [{"date": "2025-01-24", "session_load": 420},
     {"date": "2025-01-31", "session_load": 3150}]
    """
}

private extension E1RMRecord {
    static func fixture(id: Int, date: Date, value: Double) -> E1RMRecord {
        E1RMRecord(id: id, date: date, userId: 1, exerciseId: 1, e1rmDaily: value)
    }
}

private let gregorian: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    return calendar
}()

private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    gregorian.date(from: DateComponents(year: year, month: month, day: day))!
}

private actor StubAnalyticsService: AnalyticsService {
    struct Call: Equatable, Sendable {
        let exerciseId: Int?
        let from: Date
        let to: Date
    }

    private var e1rmResults: [Result<[E1RMRecord], AppError>]
    private var loadResults: [Result<[SessionLoadRecord], AppError>]
    private(set) var e1rmRequests: [Call] = []
    private(set) var loadRequests: [Call] = []

    init(e1rm: [Result<[E1RMRecord], AppError>] = [], load: [Result<[SessionLoadRecord], AppError>] = []) {
        e1rmResults = e1rm
        loadResults = load
    }

    func fetchE1RM(exerciseId: Int, from: Date, to: Date) async throws -> [E1RMRecord] {
        e1rmRequests.append(Call(exerciseId: exerciseId, from: from, to: to))
        guard !e1rmResults.isEmpty else { throw AppError.unknown }
        return try e1rmResults.removeFirst().get()
    }

    func fetchSessionLoad(from: Date, to: Date) async throws -> [SessionLoadRecord] {
        loadRequests.append(Call(exerciseId: nil, from: from, to: to))
        guard !loadResults.isEmpty else { throw AppError.unknown }
        return try loadResults.removeFirst().get()
    }
}

private final class AnalyticsRequestRecorder: @unchecked Sendable {
    struct Recorded {
        let method: String?
        let path: String?
        let query: [String: String]
    }

    private let lock = NSLock()
    private var storage: [Recorded] = []

    var requests: [Recorded] { lock.withLock { storage } }

    func record(_ request: URLRequest) {
        let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []
        let recorded = Recorded(
            method: request.httpMethod,
            // `URL.path` отрезает завершающий `/`, а именно его и нужно проверить (иначе FastAPI ответит 307).
            path: request.url?.path(percentEncoded: false),
            query: Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        )
        lock.withLock { storage.append(recorded) }
    }
}

/// Сетевая заглушка: проверяем live-сервис целиком — путь, query, декодинг, маппинг ошибок.
private final class AnalyticsStubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (Int, String)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?

    static func setHandler(_ newHandler: @escaping Handler) {
        lock.withLock { handler = newHandler }
    }

    static func makeClient() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AnalyticsStubURLProtocol.self]
        return APIClient(
            config: AppConfig(baseURL: URL(string: "http://test.local:8000")!),
            session: URLSession(configuration: configuration),
            tokenStorage: AnalyticsTokenStorage()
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

private struct AnalyticsTokenStorage: TokenStoring {
    func accessToken() async -> String? { "access" }
    func refreshToken() async -> String? { nil }
    func save(_ tokens: AuthTokens) async throws {}
    func login() async -> String? { nil }
    func saveLogin(_ login: String?) async throws {}
    func clear() async throws {}
}
