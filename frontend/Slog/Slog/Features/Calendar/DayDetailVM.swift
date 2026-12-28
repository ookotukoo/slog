import Foundation
import Observation

@Observable
@MainActor
final class DayDetailVM {
    private(set) var date: Date
    /// Тренировки дня, по `id` (контракт п. 5: порядок сервер не гарантирует).
    private(set) var state: ViewState<[Training]> = .idle
    /// Открытая тренировка → переход в TrainingDetail.
    var selectedTrainingID: Int?
    /// Ошибка pull-to-refresh при уже показанном списке.
    var refreshError: AppError?
    /// Ошибка удаления: показывается на экране тренировки, список не меняется.
    var deleteError: AppError?
    private(set) var isDeleting = false

    var title: String { titleFormatter.string(from: date) }

    @ObservationIgnored private let service: any DayDetailService
    @ObservationIgnored private let titleFormatter: DayTitleFormatter
    private var exerciseNames: [Int: String] = [:]

    init(
        date: Date,
        service: any DayDetailService,
        locale: Locale = AppLocale.current,
        timeZone: TimeZone = .current
    ) {
        self.date = date
        self.service = service
        self.titleFormatter = DayTitleFormatter(locale: locale, timeZone: timeZone)
    }

    func load(for date: Date) async {
        self.date = date
        await fetch(showsLoading: true)
    }

    func refresh() async {
        await fetch(showsLoading: !hasContent)
    }

    func retry() async {
        await load(for: date)
    }

    func training(id: Int) -> Training? {
        guard case .loaded(let trainings) = state else { return nil }
        return trainings.first { $0.id == id }
    }

    func exerciseName(for id: Int) -> String {
        exerciseNames[id] ?? String(localized: "calendar.day.exercise_fallback", defaultValue: "\(id)")
    }

    /// `true` — тренировка удалена, экран тренировки закрыт.
    @discardableResult
    func delete(training: Training) async -> Bool {
        guard !isDeleting else { return false }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await service.deleteTraining(id: training.id, on: training.date)
        } catch {
            deleteError = error as? AppError ?? .unknown
            return false
        }
        if case .loaded(let trainings) = state {
            apply(trainings.filter { $0.id != training.id })
        }
        if selectedTrainingID == training.id {
            selectedTrainingID = nil
        }
        return true
    }

    private var hasContent: Bool {
        switch state {
        case .loaded, .empty: return true
        case .idle, .loading, .error: return false
        }
    }

    private func fetch(showsLoading: Bool) async {
        if showsLoading {
            state = .loading
        }
        async let names: Void = loadExerciseNamesIfNeeded()
        do {
            apply(try await service.fetchTrainings(for: date))
        } catch is CancellationError {
            await names
            return
        } catch {
            let appError = error as? AppError ?? .unknown
            if showsLoading {
                state = .error(appError)
            } else {
                refreshError = appError
            }
        }
        await names
    }

    private func loadExerciseNamesIfNeeded() async {
        guard exerciseNames.isEmpty else { return }
        // Названия — только украшение: без них показываем «Упражнение №id», а не ошибку экрана.
        guard let exercises = try? await service.fetchExercises() else { return }
        exerciseNames = Dictionary(exercises.map { ($0.id, $0.name) }) { first, _ in first }
    }

    private func apply(_ trainings: [Training]) {
        state = trainings.isEmpty ? .empty : .loaded(trainings.sorted { $0.id < $1.id })
    }
}
