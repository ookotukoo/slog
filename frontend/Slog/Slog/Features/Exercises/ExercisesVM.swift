import Foundation
import Observation

@Observable
@MainActor
final class ExercisesVM {
    /// Весь справочник, отсортированный по `name` (контракт п. 5: порядок сервер не гарантирует).
    private(set) var state: ViewState<[Exercise]> = .idle
    /// Поиск локальный: серверного поиска в контракте нет, поэтому без debounce.
    var searchText = ""
    var selectedMuscleGroupId: Int?
    /// Открытое упражнение → переход в ExerciseDetail.
    var selectedExerciseID: Int?

    private(set) var exerciseTypes: [ExerciseType] = []
    private(set) var muscleGroups: [MuscleGroup] = []
    /// Ошибка загрузки справочников: список работает и без них, форма — нет.
    private(set) var catalogError: AppError?
    private(set) var isCatalogLoading = false

    /// Ошибка pull-to-refresh при уже показанном списке.
    var refreshError: AppError?
    /// Ошибка удаления — показывается на экране упражнения.
    var deleteError: AppError?
    private(set) var isDeleting = false

    static let systemExerciseError = AppError.validation(String(localized: "exercises.error.system_readonly"))

    @ObservationIgnored private let service: any ExercisesService
    @ObservationIgnored private let catalogService: any ExerciseCatalogService
    @ObservationIgnored private let locale: Locale

    init(
        service: any ExercisesService,
        catalogService: any ExerciseCatalogService,
        locale: Locale = AppLocale.current
    ) {
        self.service = service
        self.catalogService = catalogService
        self.locale = locale
    }

    // MARK: - Derived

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

    var isFiltering: Bool {
        selectedMuscleGroupId != nil || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Исходный список не пуст, но фильтр/поиск ничего не нашёл — это не empty state.
    var isNothingFound: Bool {
        guard case .loaded = state else { return false }
        return filteredExercises.isEmpty
    }

    /// Чипы фильтра: справочник групп, а если он не загрузился — группы из самих упражнений.
    var filterGroups: [MuscleGroup] {
        if !muscleGroups.isEmpty { return muscleGroups }
        guard case .loaded(let exercises) = state else { return [] }
        var seen = Set<Int>()
        let groups = exercises
            .flatMap(\.muscleGroupInExercise)
            .filter { seen.insert($0.id).inserted }
            .map { MuscleGroup(id: $0.id, name: $0.name) }
        return sortedByName(groups, name: \.name)
    }

    func exercise(id: Int) -> Exercise? {
        guard case .loaded(let exercises) = state else { return nil }
        return exercises.first { $0.id == id }
    }

    func typeName(for id: Int) -> String {
        exerciseTypes.first { $0.id == id }?.name ?? String(localized: "exercises.type.fallback", defaultValue: "\(id)")
    }

    // MARK: - Intents

    func load() async {
        state = .loading
        async let catalog: Void = loadCatalogIfNeeded()
        do {
            apply(try await service.list())
        } catch is CancellationError {
        } catch {
            state = .error(error as? AppError ?? .unknown)
        }
        await catalog
    }

    /// Тихое обновление: без loading-состояния, при ошибке старые данные остаются.
    func refresh() async {
        guard hasContent else {
            await load()
            return
        }
        async let catalog: Void = loadCatalogIfNeeded()
        do {
            apply(try await service.list())
        } catch is CancellationError {
        } catch {
            refreshError = error as? AppError ?? .unknown
        }
        await catalog
    }

    func resetFilters() {
        searchText = ""
        selectedMuscleGroupId = nil
    }

    func loadCatalogIfNeeded() async {
        guard exerciseTypes.isEmpty || muscleGroups.isEmpty, !isCatalogLoading else { return }
        isCatalogLoading = true
        defer { isCatalogLoading = false }
        do {
            async let types = catalogService.exerciseTypes()
            async let groups = catalogService.muscleGroups()
            let (loadedTypes, loadedGroups) = try await (types, groups)
            exerciseTypes = sortedByName(loadedTypes, name: \.name)
            muscleGroups = sortedByName(loadedGroups, name: \.name)
            catalogError = nil
        } catch is CancellationError {
        } catch {
            catalogError = error as? AppError ?? .unknown
        }
    }

    /// Возвращает ошибку для формы; `nil` — упражнение создано и уже в списке.
    func create(_ input: ExerciseInput) async -> AppError? {
        do {
            let created = try await service.create(input)
            upsert(created)
            return nil
        } catch {
            return error as? AppError ?? .unknown
        }
    }

    /// Возвращает ошибку для формы; `nil` — список обновлён ответом сервера.
    func update(_ original: Exercise, with input: ExerciseInput) async -> AppError? {
        guard !original.isGlobal else { return Self.systemExerciseError }
        let changed = Exercise(
            id: original.id,
            name: input.name,
            createdBy: original.createdBy,
            typeOfExerciseId: input.typeOfExerciseId,
            muscleGroupInExercise: input.muscleGroupInExercise,
            isGlobal: original.isGlobal
        )
        do {
            upsert(try await service.update(changed))
            return nil
        } catch {
            return error as? AppError ?? .unknown
        }
    }

    /// `true` — упражнение удалено, экран упражнения закрыт.
    @discardableResult
    func delete(_ exercise: Exercise) async -> Bool {
        guard !exercise.isGlobal else {
            deleteError = Self.systemExerciseError
            return false
        }
        guard !isDeleting else { return false }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await service.delete(id: exercise.id)
        } catch {
            deleteError = error as? AppError ?? .unknown
            return false
        }
        if case .loaded(let exercises) = state {
            apply(exercises.filter { $0.id != exercise.id })
        }
        if selectedExerciseID == exercise.id {
            selectedExerciseID = nil
        }
        await refresh()
        return true
    }

    // MARK: - Private

    private var hasContent: Bool {
        switch state {
        case .loaded, .empty: return true
        case .idle, .loading, .error: return false
        }
    }

    private func upsert(_ exercise: Exercise) {
        var exercises: [Exercise]
        if case .loaded(let current) = state {
            exercises = current
        } else {
            exercises = []
        }
        exercises.removeAll { $0.id == exercise.id }
        exercises.append(exercise)
        apply(exercises)
    }

    private func apply(_ exercises: [Exercise]) {
        state = exercises.isEmpty ? .empty : .loaded(sortedByName(exercises, name: \.name))
    }

    private func sortedByName<T: Identifiable>(_ items: [T], name: KeyPath<T, String>) -> [T] where T.ID == Int {
        items.sorted { lhs, rhs in
            let order = lhs[keyPath: name].compare(rhs[keyPath: name], options: .caseInsensitive, locale: locale)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }
    }
}
