import Foundation
import Observation

/// Выбор упражнения в шаблон. Своя копия, а не пикер из TrainingSession: фичи не зависят друг от друга.
@Observable
@MainActor
final class TemplateExercisePickerVM {
    private(set) var state: ViewState<[Exercise]> = .idle
    private(set) var muscleGroups: [MuscleGroup] = []
    var searchText = ""
    var selectedMuscleGroupId: Int?

    @ObservationIgnored private let service: any ExercisesService
    @ObservationIgnored private let catalogService: (any ExerciseCatalogService)?
    @ObservationIgnored private let locale: Locale

    init(
        service: any ExercisesService,
        catalogService: (any ExerciseCatalogService)?,
        locale: Locale = AppLocale.current
    ) {
        self.service = service
        self.catalogService = catalogService
        self.locale = locale
    }

    var filteredExercises: [Exercise] {
        guard case .loaded(let exercises) = state else { return [] }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return exercises.filter { exercise in
            let matchesGroup = selectedMuscleGroupId.map { id in
                exercise.muscleGroupInExercise.contains { $0.id == id }
            } ?? true
            let matchesQuery = query.isEmpty || exercise.name.range(
                of: query,
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: locale
            ) != nil
            return matchesGroup && matchesQuery
        }
    }

    var isNothingFound: Bool {
        guard case .loaded = state else { return false }
        return filteredExercises.isEmpty
    }

    /// Справочник групп, а если он не загрузился — группы из самих упражнений.
    var filterGroups: [MuscleGroup] {
        if !muscleGroups.isEmpty { return muscleGroups }
        guard case .loaded(let exercises) = state else { return [] }
        var seen = Set<Int>()
        let groups = exercises
            .flatMap(\.muscleGroupInExercise)
            .filter { seen.insert($0.id).inserted }
            .map { MuscleGroup(id: $0.id, name: $0.name) }
        return sorted(groups, name: \.name)
    }

    func load() async {
        state = .loading
        async let groups: Void = loadMuscleGroups()
        do {
            let exercises = try await service.list()
            state = exercises.isEmpty ? .empty : .loaded(sorted(exercises, name: \.name))
        } catch is CancellationError {
        } catch {
            state = .error(error as? AppError ?? .unknown)
        }
        await groups
    }

    func resetFilters() {
        searchText = ""
        selectedMuscleGroupId = nil
    }

    // Справочник нужен только для чипов: без него пикер работает.
    private func loadMuscleGroups() async {
        guard muscleGroups.isEmpty, let catalogService else { return }
        if let groups = try? await catalogService.muscleGroups() {
            muscleGroups = sorted(groups, name: \.name)
        }
    }

    private func sorted<T: Identifiable>(_ items: [T], name: KeyPath<T, String>) -> [T] where T.ID == Int {
        items.sorted { lhs, rhs in
            let order = lhs[keyPath: name].compare(rhs[keyPath: name], options: .caseInsensitive, locale: locale)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }
    }
}
