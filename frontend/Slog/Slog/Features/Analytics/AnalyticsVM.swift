import Foundation
import Observation
import os

@Observable
@MainActor
final class AnalyticsVM {
    private(set) var state: ViewState<AnalyticsData> = .idle
    private(set) var selectedExerciseId: Int?
    private(set) var selectedExerciseName: String?
    /// Баннер-рекомендация показывается один раз на выбор упражнения; refresh его не возвращает.
    private(set) var bannerAcknowledged = false

    /// Баннер только для загруженных данных с достоверным трендом.
    var shouldShowBanner: Bool {
        guard !bannerAcknowledged, case .loaded(let data) = state else { return false }
        return data.trendStatus != .insufficientData
    }

    var bannerMessage: String? {
        guard case .loaded(let data) = state else { return nil }
        return data.trendStatus.bannerMessage
    }

    var trendSummary: String? {
        guard case .loaded(let data) = state else { return nil }
        guard data.trendStatus != .insufficientData, let e1rmSlope = data.e1rmSlope else {
            return AnalyticsFormat.weakTrendText
        }
        return AnalyticsFormat.trendSummary(e1rmSlope: e1rmSlope, loadSlope: data.loadSlope)
    }

    @ObservationIgnored private let service: any AnalyticsService
    @ObservationIgnored private let detector: PlateauDetector
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date
    // Быстрая смена упражнения: ответ устаревшего запроса не должен перезаписать свежий.
    @ObservationIgnored private var generation = 0

    init(
        service: any AnalyticsService,
        detector: PlateauDetector = PlateauDetector(),
        calendar: Calendar = AppCalendar.current,
        now: @escaping () -> Date = Date.init
    ) {
        self.service = service
        self.detector = detector
        self.calendar = calendar
        self.now = now
    }

    func load() async {
        guard let exerciseId = selectedExerciseId else { return }
        generation += 1
        let current = generation
        state = .loading
        do {
            let data = try await fetch(exerciseId: exerciseId)
            guard current == generation else { return }
            apply(data)
        } catch {
            guard current == generation else { return }
            state = .error(error as? AppError ?? .unknown)
        }
    }

    func retry() async {
        await load()
    }

    func selectExercise(id: Int, name: String? = nil) async {
        selectedExerciseId = id
        selectedExerciseName = name
        bannerAcknowledged = false
        await load()
    }

    /// Pull-to-refresh: данные на экране не прячутся, ошибка только в лог.
    func refresh() async {
        guard let exerciseId = selectedExerciseId else { return }
        switch state {
        case .loaded, .empty:
            break
        case .idle, .loading, .error:
            await load()
            return
        }
        generation += 1
        let current = generation
        do {
            let data = try await fetch(exerciseId: exerciseId)
            guard current == generation else { return }
            apply(data)
        } catch {
            let message = (error as? AppError ?? .unknown).message
            Logger.network.info("Обновление аналитики не удалось: \(message, privacy: .public)")
        }
    }

    func acknowledgeBanner() {
        bannerAcknowledged = true
    }

    private func apply(_ data: AnalyticsData) {
        state = data.e1rmPoints.isEmpty && data.loadPoints.isEmpty ? .empty : .loaded(data)
    }

    private func fetch(exerciseId: Int) async throws -> AnalyticsData {
        let today = calendar.startOfDay(for: now())
        let start = calendar.date(byAdding: .day, value: -AppConfig.analyticsPeriodDays, to: today) ?? today

        async let e1rmRecords = service.fetchE1RM(exerciseId: exerciseId, from: start, to: today)
        async let loadRecords = service.fetchSessionLoad(from: start, to: today)
        // Порядок и агрегация — с сервера; нулями пропуски не заполняем.
        let e1rmPoints = try await e1rmRecords.map { AnalyticsPoint(date: $0.date, value: $0.e1rmDaily) }
        let loadPoints = try await loadRecords.map { AnalyticsPoint(date: $0.date, value: $0.sessionLoad) }

        let e1rmTrend = TrendAnalyzer.trend(of: e1rmPoints, periodStart: start, calendar: calendar)
        let loadTrend = TrendAnalyzer.trend(of: loadPoints, periodStart: start, calendar: calendar)
        let status = detector.detect(
            e1rmSlopePctPerWeek: e1rmTrend?.slopePctPerWeek,
            e1rmRSquared: e1rmTrend?.regression.rSquared,
            loadSlopePctPerWeek: loadTrend?.slopePctPerWeek,
            e1rmPointCount: e1rmPoints.count
        )
        return AnalyticsData(
            periodStart: start,
            periodEnd: today,
            e1rmPoints: e1rmPoints,
            loadPoints: loadPoints,
            trendStatus: status,
            e1rmSlope: e1rmTrend?.slopePctPerWeek,
            loadSlope: loadTrend?.slopePctPerWeek,
            e1rmRSquared: e1rmTrend?.regression.rSquared
        )
    }
}
