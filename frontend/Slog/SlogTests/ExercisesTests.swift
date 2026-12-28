import Foundation
import Testing
@testable import Slog

// MARK: - ExercisesVM: загрузка

@MainActor
struct ExercisesVMLoadTests {

    @Test func loadSuccessSetsLoadedSortedByName() async {
        let service = StubExercisesService(listResults: [.success([.squat, .benchPress, .pullUp])])
        let vm = makeVM(service)

        #expect(vm.state == .idle)
        await vm.load()

        #expect(vm.state == .loaded([.benchPress, .pullUp, .squat]))
    }

    @Test func emptyListSetsEmpty() async {
        let vm = makeVM(StubExercisesService(listResults: [.success([])]))

        await vm.load()

        #expect(vm.state == .empty)
        #expect(!vm.isNothingFound)
    }

    @Test func errorThenRetryLoads() async {
        let service = StubExercisesService(listResults: [.failure(.network), .success([.benchPress])])
        let vm = makeVM(service)

        await vm.load()
        #expect(vm.state == .error(.network))

        await vm.load()
        #expect(vm.state == .loaded([.benchPress]))
        #expect(await service.listCalls == 2)
    }

    @Test func refreshFailureKeepsDataAndShowsAlert() async {
        let service = StubExercisesService(listResults: [.success([.benchPress]), .failure(.server(""))])
        let vm = makeVM(service)

        await vm.load()
        await vm.refresh()

        #expect(vm.state == .loaded([.benchPress]))
        #expect(vm.refreshError == .server(""))
    }

    @Test func refreshSuccessReplacesData() async {
        let service = StubExercisesService(listResults: [.success([.benchPress]), .success([.benchPress, .squat])])
        let vm = makeVM(service)

        await vm.load()
        await vm.refresh()

        #expect(vm.state == .loaded([.benchPress, .squat]))
        #expect(vm.refreshError == nil)
    }

    @Test func catalogLoadsTypesAndGroupsSorted() async {
        let vm = makeVM(StubExercisesService(listResults: [.success([.benchPress])]))

        await vm.load()

        #expect(vm.muscleGroups.map(\.name) == ["Грудь", "Ноги", "Спина", "Трицепс"])
        #expect(vm.typeName(for: 1) == "Базовое")
        #expect(vm.typeName(for: 99) == String(localized: "exercises.type.fallback", defaultValue: "\(99)"))
    }

    @Test func catalogFailureDoesNotBreakList() async {
        let catalog = StubCatalogService(failure: .server(""))
        let vm = ExercisesVM(
            service: StubExercisesService(listResults: [.success([.benchPress, .squat])]),
            catalogService: catalog,
            locale: Locale(identifier: "ru_RU")
        )

        await vm.load()

        #expect(vm.state == .loaded([.benchPress, .squat]))
        #expect(vm.catalogError == .server(""))
        // Чипы фильтра строятся из групп самих упражнений.
        #expect(vm.filterGroups.map(\.name) == ["Грудь", "Ноги", "Трицепс"])
    }
}

// MARK: - ExercisesVM: фильтр и поиск (локальные)

@MainActor
struct ExercisesVMFilterTests {

    private func loadedVM() async -> ExercisesVM {
        let vm = makeVM(StubExercisesService(listResults: [.success([.benchPress, .squat, .pullUp])]))
        await vm.load()
        return vm
    }

    @Test func filterByMuscleGroup() async {
        let vm = await loadedVM()

        vm.selectedMuscleGroupId = MuscleGroup.chest.id
        #expect(vm.filteredExercises == [.benchPress])

        vm.selectedMuscleGroupId = nil
        #expect(vm.filteredExercises == [.benchPress, .pullUp, .squat])
    }

    @Test func emptySearchReturnsAll() async {
        let vm = await loadedVM()

        vm.searchText = ""
        #expect(vm.filteredExercises.count == 3)

        vm.searchText = "   "
        #expect(vm.filteredExercises.count == 3)
        #expect(!vm.isFiltering)
    }

    @Test func searchIsCaseInsensitiveCyrillic() async {
        let vm = await loadedVM()

        vm.searchText = "ЖИМ"
        #expect(vm.filteredExercises == [.benchPress])

        vm.searchText = "лёж"
        #expect(vm.filteredExercises == [.benchPress])

        vm.searchText = "  присед "
        #expect(vm.filteredExercises == [.squat])
    }

    @Test func searchIgnoresYoDiacritic() async {
        let vm = await loadedVM()

        vm.searchText = "леж"
        #expect(vm.filteredExercises == [.benchPress])
    }

    @Test func searchAndFilterCombine() async {
        let vm = await loadedVM()

        vm.selectedMuscleGroupId = MuscleGroup.back.id
        vm.searchText = "жим"

        #expect(vm.filteredExercises.isEmpty)
        #expect(vm.isNothingFound)
        // Исходный список не пуст — это не empty state.
        #expect(vm.state != .empty)
    }

    @Test func searchWithinSelectedGroupFindsMatch() async {
        let vm = await loadedVM()

        vm.selectedMuscleGroupId = MuscleGroup.chest.id
        vm.searchText = "жим"
        #expect(vm.filteredExercises == [.benchPress])
        #expect(!vm.isNothingFound)

        // Группа совпадает, название — нет.
        vm.searchText = "присед"
        #expect(vm.isNothingFound)
    }

    @Test func resetFiltersClearsNothingFound() async {
        let vm = await loadedVM()
        vm.searchText = "несуществующее"
        #expect(vm.isNothingFound)

        vm.resetFilters()

        #expect(!vm.isNothingFound)
        #expect(vm.searchText.isEmpty)
        #expect(vm.selectedMuscleGroupId == nil)
        #expect(vm.filteredExercises.count == 3)
    }
}

// MARK: - ExercisesVM: создание, редактирование, удаление

@MainActor
struct ExercisesVMMutationTests {

    @Test func createAddsToListFromServerResponse() async {
        let created = Exercise.fixture(id: 50, name: "Армейский жим", groups: [.shoulders(1)], isGlobal: false)
        let service = StubExercisesService(listResults: [.success([.squat])], createResults: [.success(created)])
        let vm = makeVM(service)
        await vm.load()

        let input = ExerciseInput(name: "Армейский жим", typeOfExerciseId: 1, muscleGroupInExercise: [.shoulders(1)])
        let error = await vm.create(input)

        #expect(error == nil)
        #expect(vm.state == .loaded([created, .squat]))
        #expect(await service.created == [input])
    }

    @Test func createIntoEmptyListSetsLoaded() async {
        let created = Exercise.fixture(id: 50, name: "Планка", groups: [], isGlobal: false)
        let service = StubExercisesService(listResults: [.success([])], createResults: [.success(created)])
        let vm = makeVM(service)
        await vm.load()

        _ = await vm.create(ExerciseInput(name: "Планка", typeOfExerciseId: 1, muscleGroupInExercise: []))

        #expect(vm.state == .loaded([created]))
    }

    @Test func createFailureKeepsListAndReturnsError() async {
        let service = StubExercisesService(listResults: [.success([.squat])], createResults: [.failure(.validation("Указанного типа упражнения нет."))])
        let vm = makeVM(service)
        await vm.load()

        let error = await vm.create(ExerciseInput(name: "X", typeOfExerciseId: 99, muscleGroupInExercise: []))

        #expect(error == .validation("Указанного типа упражнения нет."))
        #expect(vm.state == .loaded([.squat]))
    }

    @Test func updateSendsFullSchemaAndUsesServerResponse() async {
        let own = Exercise.ownCurl
        // Сервер вернул своё имя — показываем его, а не локальное.
        let serverVersion = Exercise.fixture(id: own.id, name: "Сгибания (сервер)", groups: [.biceps(1)], isGlobal: false)
        let service = StubExercisesService(listResults: [.success([own, .squat])], updateResults: [.success(serverVersion)])
        let vm = makeVM(service)
        await vm.load()

        let input = ExerciseInput(name: "Сгибания", typeOfExerciseId: 2, muscleGroupInExercise: [.biceps(1)])
        let error = await vm.update(own, with: input)

        #expect(error == nil)
        #expect(vm.exercise(id: own.id) == serverVersion)
        let sent = await service.updated
        #expect(sent == [Exercise(id: own.id, name: "Сгибания", createdBy: own.createdBy, typeOfExerciseId: 2,
                                  muscleGroupInExercise: [.biceps(1)], isGlobal: false)])
    }

    @Test func updateFailureKeepsOriginal() async {
        let own = Exercise.ownCurl
        let service = StubExercisesService(listResults: [.success([own])], updateResults: [.failure(.server(""))])
        let vm = makeVM(service)
        await vm.load()

        let error = await vm.update(own, with: ExerciseInput(name: "Новое", typeOfExerciseId: 1, muscleGroupInExercise: []))

        #expect(error == .server(""))
        #expect(vm.state == .loaded([own]))
    }

    @Test func updateGlobalIsRejectedWithoutRequest() async {
        let service = StubExercisesService(listResults: [.success([.benchPress])])
        let vm = makeVM(service)
        await vm.load()

        let error = await vm.update(.benchPress, with: ExerciseInput(name: "X", typeOfExerciseId: 1, muscleGroupInExercise: []))

        #expect(error == ExercisesVM.systemExerciseError)
        #expect(error?.message == String(localized: "exercises.error.system_readonly"))
        #expect(await service.updated.isEmpty)
        #expect(vm.state == .loaded([.benchPress]))
    }

    @Test func deleteSuccessRemovesAndRefreshes() async {
        let own = Exercise.ownCurl
        let service = StubExercisesService(
            listResults: [.success([own, .squat]), .success([.squat])],
            deleteResults: [.success(())]
        )
        let vm = makeVM(service)
        await vm.load()
        vm.selectedExerciseID = own.id

        let deleted = await vm.delete(own)

        #expect(deleted)
        #expect(vm.state == .loaded([.squat]))
        #expect(vm.selectedExerciseID == nil)
        #expect(vm.deleteError == nil)
        #expect(await service.deletedIDs == [own.id])
        // После удаления — тихий refresh, без перехода в loading.
        #expect(await service.listCalls == 2)
    }

    @Test func deletingLastExerciseSetsEmpty() async {
        let own = Exercise.ownCurl
        let service = StubExercisesService(listResults: [.success([own]), .success([])], deleteResults: [.success(())])
        let vm = makeVM(service)
        await vm.load()

        await vm.delete(own)

        #expect(vm.state == .empty)
    }

    @Test func deleteFailureKeepsListAndShowsError() async {
        let own = Exercise.ownCurl
        let service = StubExercisesService(listResults: [.success([own])], deleteResults: [.failure(.server("Ошибка"))])
        let vm = makeVM(service)
        await vm.load()
        vm.selectedExerciseID = own.id

        let deleted = await vm.delete(own)

        #expect(!deleted)
        #expect(vm.state == .loaded([own]))
        #expect(vm.selectedExerciseID == own.id)
        #expect(vm.deleteError == .server("Ошибка"))
        #expect(!vm.isDeleting)
    }

    @Test func deleteGlobalIsRejectedWithoutRequest() async {
        let service = StubExercisesService(listResults: [.success([.benchPress])])
        let vm = makeVM(service)
        await vm.load()

        let deleted = await vm.delete(.benchPress)

        #expect(!deleted)
        #expect(vm.deleteError == ExercisesVM.systemExerciseError)
        #expect(await service.deletedIDs.isEmpty)
        #expect(vm.state == .loaded([.benchPress]))
    }

    /// Сервер отказал (403 приходит как `.server`) — VM не падает, список цел.
    @Test func serverForbiddenOnDeleteKeepsState() async {
        let own = Exercise.ownCurl
        let forbidden = AppError.server("У Вас недостаточно прав для выполнения данного действия")
        let service = StubExercisesService(listResults: [.success([own])], deleteResults: [.failure(forbidden)])
        let vm = makeVM(service)
        await vm.load()

        await vm.delete(own)

        #expect(vm.deleteError == forbidden)
        #expect(vm.state == .loaded([own]))
    }
}

// MARK: - ExerciseDetailVM

@MainActor
struct ExerciseDetailVMTests {

    @MainActor
    private final class Spy {
        var saved = 0
        var failed = 0
        var deleted = 0

        var feedback: ExerciseDetailVM.Feedback {
            .init(saved: { self.saved += 1 }, saveFailed: { self.failed += 1 }, deleted: { self.deleted += 1 })
        }
    }

    private func makeDetail(_ service: StubExercisesService, id: Int = Exercise.ownCurl.id) async -> (ExerciseDetailVM, Spy) {
        let list = makeVM(service)
        await list.load()
        list.selectedExerciseID = id
        let spy = Spy()
        return (ExerciseDetailVM(exerciseID: id, list: list, feedback: spy.feedback), spy)
    }

    @Test func globalExerciseIsReadOnly() async {
        let (vm, _) = await makeDetail(StubExercisesService(listResults: [.success([.benchPress])]), id: Exercise.benchPress.id)

        vm.startEditing()

        #expect(!vm.canEdit)
        #expect(!vm.isEditing)
    }

    @Test func exitWithoutChangesReturnsToView() async {
        let (vm, _) = await makeDetail(StubExercisesService(listResults: [.success([.ownCurl])]))
        vm.startEditing()
        #expect(vm.isEditing)

        vm.requestExitEditing()

        #expect(!vm.isEditing)
        #expect(!vm.isDiscardAlertPresented)
    }

    @Test func exitWithChangesAsksFirst() async {
        let (vm, _) = await makeDetail(StubExercisesService(listResults: [.success([.ownCurl])]))
        vm.startEditing()
        vm.editor?.name = "Новое"

        vm.requestExitEditing()
        #expect(vm.isDiscardAlertPresented)
        #expect(vm.isEditing)

        vm.discardChanges()
        #expect(!vm.isEditing)
        #expect(vm.exercise == .ownCurl)
    }

    @Test func changesAreComparedByValue() async throws {
        let (vm, _) = await makeDetail(StubExercisesService(listResults: [.success([.ownCurl])]))
        vm.startEditing()
        let editor = try #require(vm.editor)
        let biceps = MuscleGroup(id: 6, name: "Бицепс")

        editor.setCoefficientText("1,0", for: biceps)
        #expect(!editor.hasChanges)
        editor.setCoefficientText("0,5", for: biceps)
        #expect(editor.hasChanges)
        editor.setCoefficientText("1", for: biceps)
        editor.typeId = 1
        #expect(editor.hasChanges)
        editor.typeId = 2
        editor.toggle(.chest)
        #expect(editor.hasChanges)
    }

    @Test func saveReturnsToViewWithServerData() async {
        let server = Exercise.fixture(id: 30, name: "Имя с сервера", groups: [.biceps(1)], isGlobal: false)
        let (vm, spy) = await makeDetail(StubExercisesService(listResults: [.success([.ownCurl])], updateResults: [.success(server)]))
        vm.startEditing()
        vm.editor?.name = "Новое"

        await vm.save()

        #expect(!vm.isEditing)
        #expect(vm.exercise == server)
        #expect(spy.saved == 1)
    }

    @Test func failedSaveKeepsForm() async {
        let (vm, spy) = await makeDetail(StubExercisesService(listResults: [.success([.ownCurl])], updateResults: [.failure(.network)]))
        vm.startEditing()
        vm.editor?.name = "Новое"

        await vm.save()

        #expect(vm.editor?.name == "Новое")
        #expect(vm.editor?.saveError == .network)
        #expect(spy.saved == 0)
        #expect(spy.failed == 1)
    }

    @Test func deleteClosesScreenAndRefreshesList() async {
        let service = StubExercisesService(listResults: [.success([.ownCurl, .squat]), .success([.squat])], deleteResults: [.success(())])
        let (vm, spy) = await makeDetail(service)
        vm.startEditing()

        vm.requestDelete()
        #expect(vm.isDeleteAlertPresented)
        await vm.confirmDelete()

        #expect(vm.list.selectedExerciseID == nil)
        #expect(vm.list.state == .loaded([.squat]))
        #expect(await service.listCalls == 2)
        #expect(spy.deleted == 1)
    }

    @Test func failedDeleteKeepsEditing() async {
        let (vm, spy) = await makeDetail(StubExercisesService(listResults: [.success([.ownCurl])], deleteResults: [.failure(.network)]))
        vm.startEditing()

        await vm.confirmDelete()

        #expect(vm.isEditing)
        #expect(vm.list.deleteError == .network)
        #expect(spy.deleted == 0)
    }
}

// MARK: - ExerciseFormVM

@MainActor
struct ExerciseFormVMTests {

    private func loadedParent(_ service: StubExercisesService? = nil) async -> ExercisesVM {
        let vm = makeVM(service ?? StubExercisesService(listResults: [.success([.squat])]))
        await vm.load()
        return vm
    }

    @Test func emptyFormShowsAllInlineErrors() async {
        let form = ExerciseFormVM(mode: .create, parent: await loadedParent(), locale: Locale(identifier: "ru_RU"))

        #expect(form.validatedInput() == nil)
        #expect(form.nameError == String(localized: "exercises.form.error.name_empty"))
        #expect(form.typeError == String(localized: "exercises.form.error.type_missing"))
        #expect(form.groupsError == String(localized: "exercises.form.error.groups_missing"))
    }

    @Test func nameLongerThan70IsRejected() async {
        let form = ExerciseFormVM(mode: .create, parent: await loadedParent(), locale: Locale(identifier: "ru_RU"))
        form.name = String(repeating: "я", count: 71)

        _ = form.validatedInput()
        #expect(form.nameError == String(localized: "exercises.form.error.name_too_long", defaultValue: "\(70)"))

        form.name = String(repeating: "я", count: 70)
        _ = form.validatedInput()
        #expect(form.nameError == nil)
    }

    @Test func toggledGroupGetsDefaultCoefficientWithComma() async {
        let form = ExerciseFormVM(mode: .create, parent: await loadedParent(), locale: Locale(identifier: "ru_RU"))

        form.toggle(.chest)
        #expect(form.coefficientTexts[MuscleGroup.chest.id] == "1")

        form.setCoefficientText("0,5", for: .chest)
        form.name = "  Жим  "
        form.typeId = 1

        let input = form.validatedInput()
        #expect(input == ExerciseInput(name: "Жим", typeOfExerciseId: 1,
                                       muscleGroupInExercise: [MuscleGroupCoefficient(id: 1, name: "Грудь", coefficient: 0.5)]))
    }

    /// В openapi нижняя граница строгая (`exclusiveMinimum: 0`), поэтому 0 — ошибка.
    /// Поле `coefficient` required — пустой ввод тоже ошибка.
    @Test(arguments: ["0", "0,0", "-1", "1.01", "1,01", "1,5", "1.5", "abc", "", "   "])
    func invalidCoefficientIsRejected(text: String) async {
        let form = filledForm(await loadedParent())
        form.setCoefficientText(text, for: .chest)

        #expect(form.validatedInput() == nil)
        #expect(form.coefficientErrors[MuscleGroup.chest.id] == String(localized: "exercises.form.error.coefficient"))
    }

    @Test(arguments: [("1", 1.0), ("1,0", 1.0), ("1.0", 1.0), ("0,5", 0.5), ("0.25", 0.25), ("0,01", 0.01)])
    func validCoefficientIsAccepted(text: String, expected: Double) async {
        let form = filledForm(await loadedParent())
        form.setCoefficientText(text, for: .chest)

        let input = form.validatedInput()

        #expect(input?.muscleGroupInExercise == [MuscleGroupCoefficient(id: 1, name: "Грудь", coefficient: expected)])
        #expect(form.coefficientErrors.isEmpty)
    }

    @Test func outOfRangeCoefficientBlocksSaveWithoutRequest() async {
        let service = StubExercisesService(listResults: [.success([.squat])])
        let form = filledForm(await loadedParent(service))
        form.setCoefficientText("1,01", for: .chest)

        #expect(!(await form.save()))
        #expect(form.coefficientErrors[MuscleGroup.chest.id] == String(localized: "exercises.form.error.coefficient"))
        // Ошибка инлайн, а не алертом сервера.
        #expect(form.saveError == nil)
        #expect(await service.created.isEmpty)
    }

    @Test func editingCoefficientClearsItsInlineError() async {
        let form = filledForm(await loadedParent())
        form.setCoefficientText("2", for: .chest)
        _ = form.validatedInput()
        #expect(form.coefficientErrors[MuscleGroup.chest.id] != nil)

        form.setCoefficientText("1", for: .chest)

        #expect(form.coefficientErrors[MuscleGroup.chest.id] == nil)
    }

    private func filledForm(_ parent: ExercisesVM) -> ExerciseFormVM {
        let form = ExerciseFormVM(mode: .create, parent: parent, locale: Locale(identifier: "ru_RU"))
        form.name = "Жим"
        form.typeId = 1
        form.toggle(.chest)
        return form
    }

    @Test func untoggleRemovesGroup() async {
        let form = ExerciseFormVM(mode: .create, parent: await loadedParent(), locale: Locale(identifier: "ru_RU"))
        form.toggle(.chest)
        form.toggle(.chest)

        #expect(!form.isSelected(.chest))
        #expect(form.coefficientTexts.isEmpty)
    }

    @Test func editModePrefillsFromExercise() async {
        let parent = await loadedParent(StubExercisesService(listResults: [.success([.benchPress])]))
        let form = ExerciseFormVM(mode: .edit(.benchPress), parent: parent, locale: Locale(identifier: "ru_RU"))

        #expect(form.name == "Жим лёжа")
        #expect(form.typeId == 1)
        #expect(form.coefficientTexts == [1: "1", 4: "0,5"])
        #expect(form.title == String(localized: "exercises.form.title.edit"))
    }

    @Test func saveInCreateModeCallsCreate() async {
        let created = Exercise.fixture(id: 60, name: "Жим", groups: [.chest(1)], isGlobal: false)
        let service = StubExercisesService(listResults: [.success([.squat])], createResults: [.success(created)])
        let parent = await loadedParent(service)
        let form = ExerciseFormVM(mode: .create, parent: parent, locale: Locale(identifier: "ru_RU"))
        form.name = "Жим"
        form.typeId = 1
        form.toggle(.chest)

        #expect(await form.save())
        #expect(form.saveError == nil)
        #expect(parent.exercise(id: 60) == created)
    }

    @Test func saveFailureKeepsFormWithError() async {
        let service = StubExercisesService(listResults: [.success([.squat])], createResults: [.failure(.network)])
        let form = ExerciseFormVM(mode: .create, parent: await loadedParent(service), locale: Locale(identifier: "ru_RU"))
        form.name = "Жим"
        form.typeId = 1
        form.toggle(.chest)

        #expect(!(await form.save()))
        #expect(form.saveError == .network)
        #expect(!form.isSaving)
    }
}

// MARK: - CoefficientFormat

struct CoefficientFormatTests {

    private let ru = Locale(identifier: "ru_RU")

    @Test func formatsWithCommaAndTrimsZeros() {
        #expect(CoefficientFormat.string(0.5, locale: ru) == "0,5")
        #expect(CoefficientFormat.string(1, locale: ru) == "1")
        #expect(CoefficientFormat.string(0.333, locale: ru) == "0,33")
        #expect(CoefficientFormat.string(1000, locale: ru) == "1000")
    }

    @Test func defaultLocaleIsAppLocale() {
        #expect(CoefficientFormat.string(0.75) == CoefficientFormat.string(0.75, locale: AppLocale.current))
    }

    @Test func parsesCommaAndDot() {
        #expect(CoefficientFormat.parse("0,5", locale: ru) == 0.5)
        #expect(CoefficientFormat.parse("0.5", locale: ru) == 0.5)
        #expect(CoefficientFormat.parse(" 1 ", locale: ru) == 1)
        #expect(CoefficientFormat.parse("", locale: ru) == nil)
        #expect(CoefficientFormat.parse("abc", locale: ru) == nil)
    }
}

// MARK: - Сервисы: пути и сериализация

struct ExercisesServiceTests {

    @Test func requestsMatchContract() {
        #expect(LiveExercisesService.listRequest.method == .get)
        #expect(LiveExercisesService.listRequest.path == "/exercise/all/")

        let input = ExerciseInput(name: "X", typeOfExerciseId: 1, muscleGroupInExercise: [])
        #expect(LiveExercisesService.createRequest(input).method == .post)
        #expect(LiveExercisesService.createRequest(input).path == "/exercise/add/")

        #expect(LiveExercisesService.updateRequest(.ownCurl).method == .put)
        #expect(LiveExercisesService.updateRequest(.ownCurl).path == "/exercise/30/")

        let delete = LiveExercisesService.deleteRequest(id: 30)
        #expect(delete.method == .delete)
        #expect(delete.path == "/exercise/30/")
        #expect(delete.requiresAuth)
    }

    @Test func catalogRequestsMatchContract() {
        #expect(LiveExerciseCatalogService.exerciseTypesRequest.method == .get)
        #expect(LiveExerciseCatalogService.exerciseTypesRequest.path == "/typeofexercise/all/")
        #expect(LiveExerciseCatalogService.muscleGroupsRequest.method == .get)
        #expect(LiveExerciseCatalogService.muscleGroupsRequest.path == "/musclegroup/all/")
    }

    @Test func exerciseInputSerializesAllFields() throws {
        let input = ExerciseInput(
            name: "Жим лёжа",
            typeOfExerciseId: 3,
            muscleGroupInExercise: [
                MuscleGroupCoefficient(id: 1, name: "Грудь", coefficient: 1),
                MuscleGroupCoefficient(id: 5, name: "Трицепс", coefficient: 0.5)
            ]
        )

        try expectJSON(input, equals: """
        {
          "name": "Жим лёжа",
          "type_of_exercise_id": 3,
          "muscle_group_in_exercise": [
            {"id": 1, "name": "Грудь", "coefficient": 1},
            {"id": 5, "name": "Трицепс", "coefficient": 0.5}
          ]
        }
        """)
    }

    @Test func updateBodyIsFullExercisesSchema() throws {
        try expectJSON(Exercise.ownCurl, equals: """
        {
          "id": 30, "name": "Сгибания на бицепс", "created_by": 7, "type_of_exercise_id": 2,
          "muscle_group_in_exercise": [{"id": 6, "name": "Бицепс", "coefficient": 1}],
          "is_global": false
        }
        """)
    }

    private func expectJSON<T: Encodable>(_ value: T, equals json: String) throws {
        let encoded = try JSONCoding.makeEncoder().encode(value)
        let actual = try JSONSerialization.jsonObject(with: encoded) as AnyObject
        let expected = try JSONSerialization.jsonObject(with: Data(json.utf8)) as AnyObject
        #expect(actual.isEqual(expected), "encoded: \(String(decoding: encoded, as: UTF8.self))")
    }
}

// MARK: - Helpers

@MainActor
private func makeVM(_ service: StubExercisesService) -> ExercisesVM {
    ExercisesVM(service: service, catalogService: StubCatalogService(), locale: Locale(identifier: "ru_RU"))
}

private extension MuscleGroup {
    static let chest = MuscleGroup(id: 1, name: "Грудь")
    static let legs = MuscleGroup(id: 2, name: "Ноги")
    static let back = MuscleGroup(id: 3, name: "Спина")
    static let triceps = MuscleGroup(id: 4, name: "Трицепс")
}

private extension MuscleGroupCoefficient {
    static func chest(_ k: Double) -> Self { .init(id: 1, name: "Грудь", coefficient: k) }
    static func legs(_ k: Double) -> Self { .init(id: 2, name: "Ноги", coefficient: k) }
    static func triceps(_ k: Double) -> Self { .init(id: 4, name: "Трицепс", coefficient: k) }
    static func shoulders(_ k: Double) -> Self { .init(id: 5, name: "Плечи", coefficient: k) }
    static func biceps(_ k: Double) -> Self { .init(id: 6, name: "Бицепс", coefficient: k) }
}

private extension Exercise {
    static func fixture(id: Int, name: String, groups: [MuscleGroupCoefficient], isGlobal: Bool, type: Int = 1) -> Exercise {
        Exercise(id: id, name: name, createdBy: isGlobal ? 1 : 7, typeOfExerciseId: type,
                 muscleGroupInExercise: groups, isGlobal: isGlobal)
    }

    static let benchPress = fixture(id: 10, name: "Жим лёжа", groups: [.chest(1), .triceps(0.5)], isGlobal: true)
    static let squat = fixture(id: 11, name: "Приседания", groups: [.legs(1)], isGlobal: true)
    // Группа «Спина» у подтягиваний намеренно не задана: проверяем «ничего не найдено».
    static let pullUp = fixture(id: 12, name: "Подтягивания", groups: [], isGlobal: true)
    static let ownCurl = fixture(id: 30, name: "Сгибания на бицепс", groups: [.biceps(1)], isGlobal: false, type: 2)
}

private actor StubExercisesService: ExercisesService {
    private var listResults: [Result<[Exercise], AppError>]
    private var createResults: [Result<Exercise, AppError>]
    private var updateResults: [Result<Exercise, AppError>]
    private var deleteResults: [Result<Void, AppError>]
    private(set) var listCalls = 0
    private(set) var created: [ExerciseInput] = []
    private(set) var updated: [Exercise] = []
    private(set) var deletedIDs: [Int] = []

    init(
        listResults: [Result<[Exercise], AppError>],
        createResults: [Result<Exercise, AppError>] = [],
        updateResults: [Result<Exercise, AppError>] = [],
        deleteResults: [Result<Void, AppError>] = []
    ) {
        self.listResults = listResults
        self.createResults = createResults
        self.updateResults = updateResults
        self.deleteResults = deleteResults
    }

    func list() async throws -> [Exercise] {
        listCalls += 1
        guard !listResults.isEmpty else { throw AppError.unknown }
        return try listResults.removeFirst().get()
    }

    func create(_ input: ExerciseInput) async throws -> Exercise {
        created.append(input)
        guard !createResults.isEmpty else { throw AppError.unknown }
        return try createResults.removeFirst().get()
    }

    func update(_ exercise: Exercise) async throws -> Exercise {
        updated.append(exercise)
        guard !updateResults.isEmpty else { throw AppError.unknown }
        return try updateResults.removeFirst().get()
    }

    func delete(id: Int) async throws {
        guard !deleteResults.isEmpty else { throw AppError.unknown }
        try deleteResults.removeFirst().get()
        deletedIDs.append(id)
    }
}

private struct StubCatalogService: ExerciseCatalogService {
    var failure: AppError?

    func exerciseTypes() async throws -> [ExerciseType] {
        if let failure { throw failure }
        return [ExerciseType(id: 2, name: "Изолирующее"), ExerciseType(id: 1, name: "Базовое")]
    }

    func muscleGroups() async throws -> [MuscleGroup] {
        if let failure { throw failure }
        return [.triceps, .back, .chest, .legs]
    }
}
