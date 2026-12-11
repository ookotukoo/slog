import Foundation
import Observation

/// Выбор упражнения в шаблон. Своя копия, а не пикер из TrainingSession: фичи не зависят друг от друга.
@Observable
@MainActor
final class TemplateExercisePickerVM {
    private(set) var state: ViewState<[Exercise]> = .idle
    var searchText = ""

    @ObservationIgnored private let service: any ExercisesService
    @ObservationIgnored private let locale: Locale

    init(service: any ExercisesService, locale: Locale = AppLocale.current) {
        self.service = service
        self.locale = locale
    }

    var filteredExercises: [Exercise] {
        guard case .loaded(let exercises) = state else { return [] }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return exercises }
        return exercises.filter {
            $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil
        }
    }

    var isNothingFound: Bool {
        guard case .loaded = state else { return false }
        return filteredExercises.isEmpty
    }

    func load() async {
        state = .loading
        do {
            let exercises = try await service.list()
            state = exercises.isEmpty ? .empty : .loaded(exercises.sorted { lhs, rhs in
                let order = lhs.name.compare(rhs.name, options: .caseInsensitive, locale: locale)
                return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
            })
        } catch is CancellationError {
        } catch {
            state = .error(error as? AppError ?? .unknown)
        }
    }
}
