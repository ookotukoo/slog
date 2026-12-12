import Foundation
import Testing
@testable import Slog

@MainActor
struct ExercisePickerTests {
    private func loadedVM(
        exercises: [Exercise] = [.bench, .squat, .dips],
        catalog: PickerCatalogStub = PickerCatalogStub(),
        excluded: Set<Int> = [],
        onSelect: @escaping (Exercise) -> Void = { _ in }
    ) async -> ExercisePickerVM {
        let vm = ExercisePickerVM(
            service: PickerExercisesStub(result: .success(exercises)),
            catalogService: catalog,
            excludedExerciseIds: excluded,
            onSelect: onSelect,
            locale: Locale(identifier: "ru_RU")
        )
        await vm.load()
        return vm
    }

    @Test func loadsSortedByName() async {
        let vm = await loadedVM()
        #expect(vm.state == .loaded([.bench, .dips, .squat]))
    }

    @Test func emptyListGivesEmptyState() async {
        let vm = await loadedVM(exercises: [])
        #expect(vm.state == .empty)
        #expect(!vm.isNothingFound)
    }

    @Test func listFailureGivesErrorState() async {
        let vm = ExercisePickerVM(
            service: PickerExercisesStub(result: .failure(.network)),
            catalogService: PickerCatalogStub(),
            excludedExerciseIds: [],
            onSelect: { _ in }
        )
        await vm.load()
        #expect(vm.state == .error(.network))
    }

    @Test func searchIsCaseAndDiacriticInsensitive() async {
        let vm = await loadedVM()
        vm.searchText = "  ЛЕЖ "
        #expect(vm.filteredExercises.map(\.id) == [10])
    }

    @Test func groupsComeFromCatalogSorted() async {
        let vm = await loadedVM()
        #expect(vm.filterGroups.map(\.name) == ["Грудь", "Ноги", "Спина", "Трицепс"])
    }

    @Test func groupFilterCombinesWithSearch() async {
        let vm = await loadedVM()
        vm.selectedMuscleGroupId = 4
        #expect(vm.filteredExercises.map(\.id) == [10, 30])

        vm.searchText = "отжим"
        #expect(vm.filteredExercises.map(\.id) == [30])

        // Группа из справочника без упражнений — «ничего не найдено», а не empty state.
        vm.searchText = ""
        vm.selectedMuscleGroupId = 3
        #expect(vm.isNothingFound)
        #expect(vm.state != .empty)
    }

    @Test func resetFiltersClearsSearchAndGroup() async {
        let vm = await loadedVM()
        vm.selectedMuscleGroupId = 2
        vm.searchText = "жим"
        #expect(vm.isNothingFound)

        vm.resetFilters()

        #expect(vm.searchText.isEmpty)
        #expect(vm.selectedMuscleGroupId == nil)
        #expect(vm.filteredExercises.count == 3)
    }

    @Test func catalogFailureBuildsGroupsFromExercises() async {
        let vm = await loadedVM(catalog: PickerCatalogStub(failure: .server("Ошибка")))
        #expect(vm.muscleGroups.isEmpty)
        #expect(vm.filterGroups.map(\.name) == ["Грудь", "Ноги", "Трицепс"])
        #expect(vm.filteredExercises.count == 3)
    }

    @Test func excludedExercisesStayVisibleButCannotBeSelected() async {
        var selected: [Int] = []
        let vm = await loadedVM(excluded: [10]) { selected.append($0.id) }

        #expect(vm.filteredExercises.map(\.id) == [10, 30, 20])
        #expect(vm.isExcluded(.bench))
        #expect(!vm.isExcluded(.squat))
        #expect(!vm.select(.bench))
        #expect(selected.isEmpty)
    }

    @Test func selectCallsOnSelect() async {
        var selected: [Int] = []
        let vm = await loadedVM(excluded: [10]) { selected.append($0.id) }

        #expect(vm.select(.squat))
        #expect(selected == [20])
    }

    @Test func emptyExcludedSetAllowsEverything() async {
        let vm = await loadedVM()
        #expect(vm.filteredExercises.allSatisfy { !vm.isExcluded($0) })
    }
}

private struct PickerCatalogStub: ExerciseCatalogService {
    var failure: AppError?

    func exerciseTypes() async throws -> [ExerciseType] { [] }

    func muscleGroups() async throws -> [MuscleGroup] {
        if let failure { throw failure }
        return [
            MuscleGroup(id: 4, name: "Трицепс"), MuscleGroup(id: 3, name: "Спина"),
            MuscleGroup(id: 1, name: "Грудь"), MuscleGroup(id: 2, name: "Ноги")
        ]
    }
}

private struct PickerExercisesStub: ExercisesService {
    let result: Result<[Exercise], AppError>

    func list() async throws -> [Exercise] { try result.get() }
    func create(_ input: ExerciseInput) async throws -> Exercise { throw AppError.unknown }
    func update(_ exercise: Exercise) async throws -> Exercise { throw AppError.unknown }
    func delete(id: Int) async throws { throw AppError.unknown }
}

private extension Exercise {
    static let bench = Exercise(
        id: 10, name: "Жим лёжа", createdBy: 1, typeOfExerciseId: 1,
        muscleGroupInExercise: [
            MuscleGroupCoefficient(id: 1, name: "Грудь", coefficient: 1),
            MuscleGroupCoefficient(id: 4, name: "Трицепс", coefficient: 0.5)
        ],
        isGlobal: true
    )
    static let squat = Exercise(
        id: 20, name: "Присед", createdBy: 1, typeOfExerciseId: 1,
        muscleGroupInExercise: [MuscleGroupCoefficient(id: 2, name: "Ноги", coefficient: 1)],
        isGlobal: true
    )
    static let dips = Exercise(
        id: 30, name: "Отжимания на брусьях", createdBy: 1, typeOfExerciseId: 1,
        muscleGroupInExercise: [MuscleGroupCoefficient(id: 4, name: "Трицепс", coefficient: 1)],
        isGlobal: true
    )
}
