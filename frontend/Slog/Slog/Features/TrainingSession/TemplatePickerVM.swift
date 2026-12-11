import Foundation
import Observation

@Observable
@MainActor
final class TemplatePickerVM {
    /// Шаблоны сразу с `details`: тап по строке не требует второго запроса.
    private(set) var state: ViewState<[TrainingTemplate]> = .idle

    @ObservationIgnored private let service: any TemplatesService
    @ObservationIgnored private let exercisesService: any ExercisesService
    @ObservationIgnored private let locale: Locale
    private var exerciseNames: [Int: String] = [:]

    init(
        service: any TemplatesService,
        exercisesService: any ExercisesService,
        locale: Locale = AppLocale.current
    ) {
        self.service = service
        self.exercisesService = exercisesService
        self.locale = locale
    }

    func load() async {
        state = .loading
        async let names: Void = loadExerciseNamesIfNeeded()
        do {
            let templates = try await service.all()
            state = templates.isEmpty ? .empty : .loaded(sorted(templates))
        } catch is CancellationError {
        } catch {
            state = .error(error as? AppError ?? .unknown)
        }
        await names
    }

    func exerciseName(for id: Int) -> String {
        exerciseNames[id] ?? ActiveTrainingVM.defaultExerciseName(id)
    }

    // Названия упражнений в шаблоне не приходят; без справочника карточки подпишутся «Упражнение №id».
    private func loadExerciseNamesIfNeeded() async {
        guard exerciseNames.isEmpty, let exercises = try? await exercisesService.list() else { return }
        exerciseNames = Dictionary(exercises.map { ($0.id, $0.name) }) { first, _ in first }
    }

    private func sorted(_ templates: [TrainingTemplate]) -> [TrainingTemplate] {
        templates.sorted { lhs, rhs in
            let order = lhs.name.compare(rhs.name, options: .caseInsensitive, locale: locale)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }
    }
}
