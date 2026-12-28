import Foundation
import Testing
@testable import Slog

// MARK: - DayDetailVM

@MainActor
struct DayDetailVMTests {

    @Test func loadSuccessSetsLoadedSortedByID() async {
        let service = StubDayDetailService(fetchResults: [.success([.fixture(id: 9), .fixture(id: 3)])])
        let vm = makeVM(service: service)

        #expect(vm.state == .idle)
        await vm.load(for: day(2026, 12, 7))

        #expect(vm.state == .loaded([.fixture(id: 3), .fixture(id: 9)]))
        #expect(await service.fetchedDates == [day(2026, 12, 7)])
    }

    @Test func emptyResponseSetsEmpty() async {
        let vm = makeVM(service: StubDayDetailService(fetchResults: [.success([])]))

        await vm.load(for: day(2026, 12, 7))

        #expect(vm.state == .empty)
    }

    @Test func errorThenRetryLoads() async {
        let service = StubDayDetailService(fetchResults: [.failure(.network), .success([.fixture(id: 1)])])
        let vm = makeVM(service: service)

        await vm.load(for: day(2026, 12, 7))
        #expect(vm.state == .error(.network))

        await vm.retry()
        #expect(vm.state == .loaded([.fixture(id: 1)]))
        #expect(await service.fetchedDates.count == 2)
    }

    @Test func refreshFailureKeepsListAndShowsAlert() async {
        let service = StubDayDetailService(fetchResults: [.success([.fixture(id: 1)]), .failure(.server(""))])
        let vm = makeVM(service: service)

        await vm.load(for: day(2026, 12, 7))
        await vm.refresh()

        #expect(vm.state == .loaded([.fixture(id: 1)]))
        #expect(vm.refreshError == .server(""))
    }

    @Test func exerciseNamesComeFromCatalogWithFallback() async {
        let service = StubDayDetailService(
            fetchResults: [.success([.fixture(id: 1)])],
            exercises: [Exercise(id: 12, name: "Жим лёжа", createdBy: 7, typeOfExerciseId: 1,
                                 muscleGroupInExercise: [], isGlobal: true)]
        )
        let vm = makeVM(service: service)

        await vm.load(for: day(2026, 12, 7))

        #expect(vm.exerciseName(for: 12) == "Жим лёжа")
        #expect(vm.exerciseName(for: 99) == String(localized: "calendar.day.exercise_fallback", defaultValue: "\(99)"))
    }

    @Test func deleteSuccessRemovesTrainingAndClosesDetail() async {
        let first = Training.fixture(id: 1)
        let second = Training.fixture(id: 2)
        let service = StubDayDetailService(fetchResults: [.success([first, second])], deleteResults: [.success(())])
        let vm = makeVM(service: service)
        await vm.load(for: day(2026, 12, 7))
        vm.selectedTrainingID = 2

        let deleted = await vm.delete(training: second)

        #expect(deleted)
        #expect(vm.state == .loaded([first]))
        #expect(vm.selectedTrainingID == nil)
        #expect(vm.deleteError == nil)
        #expect(await service.deleted == [StubDayDetailService.Deletion(id: 2, date: day(2026, 12, 7))])
    }

    @Test func deletingLastTrainingSetsEmpty() async {
        let only = Training.fixture(id: 1)
        let service = StubDayDetailService(fetchResults: [.success([only])], deleteResults: [.success(())])
        let vm = makeVM(service: service)
        await vm.load(for: day(2026, 12, 7))

        await vm.delete(training: only)

        #expect(vm.state == .empty)
    }

    @Test func deleteFailureKeepsListAndShowsError() async {
        let training = Training.fixture(id: 1)
        let service = StubDayDetailService(fetchResults: [.success([training])], deleteResults: [.failure(.server(""))])
        let vm = makeVM(service: service)
        await vm.load(for: day(2026, 12, 7))
        vm.selectedTrainingID = 1

        let deleted = await vm.delete(training: training)

        #expect(!deleted)
        #expect(vm.state == .loaded([training]))
        #expect(vm.selectedTrainingID == 1)
        #expect(vm.deleteError == .server(""))
        #expect(!vm.isDeleting)
    }

    @Test func titleUsesRussianLocale() {
        let vm = makeVM(service: StubDayDetailService(fetchResults: []))

        #expect(vm.title == "7 декабря 2026, понедельник")
    }

    @Test func defaultTitleUsesAppLocale() {
        let vm = DayDetailVM(date: day(2026, 12, 8), service: StubDayDetailService(fetchResults: []))

        #expect(vm.title == DayTitleFormatter(locale: AppLocale.current).string(from: day(2026, 12, 8)))
    }

    private func makeVM(service: StubDayDetailService) -> DayDetailVM {
        DayDetailVM(date: day(2026, 12, 7), service: service, locale: Locale(identifier: "ru_RU"), timeZone: .current)
    }
}

// MARK: - DayTitleFormatter

struct DayTitleFormatterTests {

    @Test func russianUsesGenitiveMonthAndWeekday() {
        let formatter = DayTitleFormatter(locale: Locale(identifier: "ru_RU"), timeZone: .current)

        #expect(formatter.string(from: day(2026, 12, 8)) == "8 декабря 2026, вторник")
        #expect(formatter.string(from: day(2026, 3, 1)) == "1 марта 2026, воскресенье")
    }

    @Test func defaultLocaleIsAppLocale() {
        #expect(DayTitleFormatter().string(from: day(2026, 12, 8))
                == DayTitleFormatter(locale: AppLocale.current).string(from: day(2026, 12, 8)))
    }

    @Test func russianFormatterOnMondayInJanuary() {
        let formatter = DayTitleFormatter(locale: Locale(identifier: "ru_RU"), timeZone: .current)

        #expect(formatter.string(from: day(2027, 1, 4)) == "4 января 2027, понедельник")
    }

    /// Заголовок навбара DayDetailView и VoiceOver-метка ячейки календаря.
    @Test func dayMonthIsRussianGenitive() {
        let ru = Locale(identifier: "ru_RU")
        #expect(DayTitleFormatter.dayMonth(from: day(2026, 12, 8), locale: ru) == "8 декабря")
        #expect(DayTitleFormatter.dayMonth(from: day(2027, 1, 1), locale: ru) == "1 января")
        #expect(DayTitleFormatter.dayMonth(from: day(2027, 1, 1)) == DayTitleFormatter.dayMonth(from: day(2027, 1, 1), locale: AppLocale.current))
    }

    @Test func monthAndWeekdayFollowLocale() {
        let formatter = DayTitleFormatter(locale: Locale(identifier: "en_US"), timeZone: .current)

        #expect(formatter.string(from: day(2026, 12, 8)) == "8 December 2026, Tuesday")
    }
}

// MARK: - LiveDayDetailService

struct DayDetailServiceTests {

    @Test func trainingsRequestMatchesContract() {
        let request = LiveDayDetailService.trainingsRequest(for: day(2026, 12, 7))

        #expect(request.method == .get)
        #expect(request.path == "/calendar/2026-12-07/")
        #expect(request.query.isEmpty)
        #expect(request.requiresAuth)
    }

    @Test func deleteRequestHasNoTrailingSlash() {
        let request = LiveDayDetailService.deleteRequest(id: 42, on: day(2026, 12, 7))

        #expect(request.method == .delete)
        #expect(request.path == "/calendar/2026-12-07/42")
        #expect(request.requiresAuth)
    }

    @Test func exercisesRequestMatchesContract() {
        let request = LiveDayDetailService.exercisesRequest

        #expect(request.method == .get)
        #expect(request.path == "/exercise/all/")
    }
}

// MARK: - TrainingFormat

struct TrainingFormatTests {

    // Единица «кг» из каталога зависит от языка процесса — сравниваем с ключом;
    // сам текст закреплён в LocalizationCatalogTests.
    private func kg(_ number: String) -> String {
        String(localized: "calendar.format.weight_kg", defaultValue: "\(number)")
    }

    @Test func weightUsesLocaleDecimalSeparator() {
        #expect(TrainingFormat.weight(62.5, locale: Locale(identifier: "ru_RU")) == kg("62,5"))
        #expect(TrainingFormat.weight(600, locale: Locale(identifier: "ru_RU")) == kg("600"))
        #expect(TrainingFormat.weight(62.5, locale: Locale(identifier: "en_US")) == kg("62.5"))
    }

    @Test func defaultsUseAppLocale() {
        #expect(TrainingFormat.weight(2.25) == TrainingFormat.weight(2.25, locale: AppLocale.current))
        #expect(TrainingFormat.duration(seconds: 3_900) == TrainingFormat.duration(seconds: 3_900, locale: AppLocale.current))
    }

    @Test func russianDurationUnits() {
        // Точный вид сокращений задаёт ICU — проверяем, что единицы русские.
        let duration = TrainingFormat.duration(seconds: 3_900, locale: Locale(identifier: "ru_RU"))
        #expect(duration.contains("ч"))
        #expect(duration.contains("мин"))
    }
}

// MARK: - TrainingDetailVM (Task 10)

@MainActor
struct TrainingDetailVMTests {

    @Test func viewModeShowsCommentAndSRPEWhenPresent() async {
        let (detail, _, _) = await makeDetail(training: .fixture(id: 1, comment: "  Отлично  "))

        #expect(detail.mode == .view)
        #expect(detail.training?.sRPE == 7)
        #expect(detail.comment == "Отлично")
    }

    @Test func emptyCommentIsHidden() async {
        let (detail, _, _) = await makeDetail(training: .fixture(id: 1, comment: "   "))

        #expect(detail.comment == nil)
    }

    @Test func startEditingPrefillsForm() async throws {
        let (detail, _, _) = await makeDetail(training: .fixture(id: 1))

        detail.startEditing()

        #expect(detail.mode == .edit)
        let editor = try #require(detail.editor)
        #expect(editor.mode == .edit(trainingId: 1))
        #expect(editor.draftSRPE == 7)
        #expect(editor.durationParts.totalSeconds == 3600)
        #expect(editor.exercises[0].sets[0].rest == 90)
    }

    @Test func backWithoutChangesReturnsToViewWithoutAlert() async {
        let (detail, _, _) = await makeDetail(training: .fixture(id: 1))
        detail.startEditing()

        detail.requestExitEditing()

        #expect(!detail.isDiscardAlertPresented)
        #expect(detail.mode == .view)
        #expect(detail.editor == nil)
    }

    @Test func backWithChangesAsksAndCancelKeepsEditing() async throws {
        let (detail, _, _) = await makeDetail(training: .fixture(id: 1))
        detail.startEditing()
        let editor = try #require(detail.editor)
        editor.draftComment = "новый"

        detail.requestExitEditing()
        #expect(detail.isDiscardAlertPresented)

        // «Продолжить редактирование» — нативная .cancel: просто закрывает алерт.
        detail.isDiscardAlertPresented = false

        #expect(detail.mode == .edit)
        #expect(detail.editor === editor)
        #expect(editor.draftComment == "новый")
    }

    @Test func discardResetsFormAndStaysOnScreen() async throws {
        let (detail, day, service) = await makeDetail(training: .fixture(id: 1))
        detail.startEditing()
        try #require(detail.editor).draftComment = "новый"
        detail.requestExitEditing()

        detail.discardChanges()

        #expect(detail.mode == .view)
        #expect(detail.training == .fixture(id: 1))
        #expect(day.selectedTrainingID == 1)
        #expect(await service.updated.isEmpty)
        detail.startEditing()
        #expect(detail.editor?.draftComment == "")
    }

    @Test func saveSendsPutShowsServerValuesAndRefreshesDay() async throws {
        let server = Training.fixture(id: 1, comment: "с сервера", totalWeight: 999)
        let (detail, day, service) = await makeDetail(
            training: .fixture(id: 1),
            refreshResults: [.success([server])],
            updateResults: [.success(server)]
        )
        detail.startEditing()
        try #require(detail.editor).draftSRPE = 9

        await detail.save()

        let body = try #require(await service.updated.first)
        #expect(body.id == 1)
        #expect(body.date == day.date)
        #expect(body.sRPE == 9)
        #expect(detail.mode == .view)
        #expect(detail.editor == nil)
        #expect(detail.training == server)
        #expect(day.state == .loaded([server]))
    }

    @Test func failedSaveStaysInEditWithData() async throws {
        let (detail, _, _) = await makeDetail(training: .fixture(id: 1), updateResults: [.failure(.network)])
        detail.startEditing()
        let editor = try #require(detail.editor)
        editor.draftComment = "не потерять"

        await detail.save()

        #expect(detail.mode == .edit)
        #expect(detail.editor === editor)
        #expect(editor.saveError == .network)
        #expect(editor.draftComment == "не потерять")
    }

    @Test func deleteFromEditClosesScreenAndRefreshesDay() async throws {
        let other = Training.fixture(id: 2)
        var warnings = 0
        let dayService = StubDayDetailService(
            fetchResults: [.success([.fixture(id: 1), other]), .success([other])],
            deleteResults: [.success(())]
        )
        let dayVM = makeVM(service: dayService)
        await dayVM.load(for: day(2026, 12, 7))
        dayVM.selectedTrainingID = 1
        let detail = TrainingDetailVM(
            trainingID: 1, day: dayVM, service: StubEditTrainingService(),
            feedback: TrainingFeedback(setCompleted: {}, saveSucceeded: {}, saveFailed: {}),
            warning: { warnings += 1 }
        )
        detail.startEditing()

        detail.requestDelete()
        #expect(detail.isDeleteAlertPresented)
        await detail.confirmDelete()

        #expect(await dayService.deleted == [StubDayDetailService.Deletion(id: 1, date: day(2026, 12, 7))])
        #expect(dayVM.selectedTrainingID == nil)
        #expect(dayVM.state == .loaded([other]))
        #expect(await dayService.fetchedDates.count == 2)
        #expect(warnings == 1)
    }

    @Test func failedDeleteKeepsScreen() async {
        var warnings = 0
        let dayService = StubDayDetailService(fetchResults: [.success([.fixture(id: 1)])], deleteResults: [.failure(.server(""))])
        let dayVM = makeVM(service: dayService)
        await dayVM.load(for: day(2026, 12, 7))
        dayVM.selectedTrainingID = 1
        let detail = TrainingDetailVM(trainingID: 1, day: dayVM, service: StubEditTrainingService(), warning: { warnings += 1 })

        await detail.confirmDelete()

        #expect(dayVM.selectedTrainingID == 1)
        #expect(dayVM.deleteError == .server(""))
        #expect(warnings == 0)
    }

    /// Создание из DayDetail: дата дня, без таймеров; после сохранения refresh показывает новую тренировку.
    @Test func createFromDayUsesDayDateAndRefreshShowsNewTraining() async throws {
        let created = Training.fixture(id: 5)
        let dayService = StubDayDetailService(fetchResults: [.success([]), .success([created])])
        let dayVM = makeVM(service: dayService)
        await dayVM.load(for: day(2026, 12, 7))
        #expect(dayVM.state == .empty)
        let service = StubEditTrainingService(createResults: [.success(created)])
        // «Сегодня» фиксируем позже дня тренировки, чтобы тест не зависел от системной даты.
        let flow = TrainingCreateFlow(
            feedback: TrainingFeedback(setCompleted: {}, saveSucceeded: {}, saveFailed: {}),
            now: { day(2026, 12, 9) }
        )
        flow.begin(date: dayVM.date)
        flow.choose(.free, service: service)
        let session = try #require(flow.session)
        #expect(session.trainingDate == day(2026, 12, 7))
        #expect(session.startTime == nil)
        #expect(session.mode == .create)
        session.addExercise(Exercise(id: 12, name: "Жим", createdBy: 1, typeOfExerciseId: 1, muscleGroupInExercise: [], isGlobal: true))
        session.addSet(exerciseId: 12)
        let set = try #require(session.exercises[0].sets.first?.id)
        session.updateSet(exerciseId: 12, setId: set, weight: 60, reps: 10)
        session.setDuration(DurationParts(hours: 1, minutes: 0, seconds: 0))

        await session.save(sRPE: 7, comment: nil)
        await dayVM.refresh()

        #expect(await service.createdDates == [day(2026, 12, 7)])
        #expect(dayVM.state == .loaded([created]))
    }

    private func makeVM(service: StubDayDetailService) -> DayDetailVM {
        DayDetailVM(date: day(2026, 12, 7), service: service, locale: Locale(identifier: "ru_RU"), timeZone: .current)
    }

    private func makeDetail(
        training: Training,
        refreshResults: [Result<[Training], AppError>] = [],
        updateResults: [Result<Training, AppError>] = []
    ) async -> (TrainingDetailVM, DayDetailVM, StubEditTrainingService) {
        let dayVM = makeVM(service: StubDayDetailService(fetchResults: [.success([training])] + refreshResults))
        await dayVM.load(for: day(2026, 12, 7))
        dayVM.selectedTrainingID = training.id
        let service = StubEditTrainingService(updateResults: updateResults)
        let detail = TrainingDetailVM(
            trainingID: training.id, day: dayVM, service: service,
            feedback: TrainingFeedback(setCompleted: {}, saveSucceeded: {}, saveFailed: {}),
            warning: {}
        )
        return (detail, dayVM, service)
    }
}

// MARK: - Helpers

private actor StubEditTrainingService: TrainingService {
    private var createResults: [Result<Training, AppError>]
    private var updateResults: [Result<Training, AppError>]
    private(set) var createdDates: [Date] = []
    private(set) var updated: [Training] = []

    init(createResults: [Result<Training, AppError>] = [], updateResults: [Result<Training, AppError>] = []) {
        self.createResults = createResults
        self.updateResults = updateResults
    }

    func create(_ input: TrainingInput, date: Date) async throws -> Training {
        createdDates.append(date)
        guard !createResults.isEmpty else { throw AppError.unknown }
        return try createResults.removeFirst().get()
    }

    func update(_ training: Training) async throws -> Training {
        updated.append(training)
        guard !updateResults.isEmpty else { throw AppError.unknown }
        return try updateResults.removeFirst().get()
    }
}

private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    return calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

private actor StubDayDetailService: DayDetailService {
    struct Deletion: Equatable, Sendable {
        let id: Int
        let date: Date
    }

    private var fetchResults: [Result<[Training], AppError>]
    private var deleteResults: [Result<Void, AppError>]
    private let exercises: [Exercise]
    private(set) var fetchedDates: [Date] = []
    private(set) var deleted: [Deletion] = []

    init(
        fetchResults: [Result<[Training], AppError>],
        deleteResults: [Result<Void, AppError>] = [],
        exercises: [Exercise] = []
    ) {
        self.fetchResults = fetchResults
        self.deleteResults = deleteResults
        self.exercises = exercises
    }

    func fetchTrainings(for date: Date) async throws -> [Training] {
        fetchedDates.append(date)
        guard !fetchResults.isEmpty else { throw AppError.unknown }
        return try fetchResults.removeFirst().get()
    }

    func deleteTraining(id: Int, on date: Date) async throws {
        guard !deleteResults.isEmpty else { throw AppError.unknown }
        try deleteResults.removeFirst().get()
        deleted.append(Deletion(id: id, date: date))
    }

    func fetchExercises() async throws -> [Exercise] {
        exercises
    }
}

private extension Training {
    static func fixture(id: Int, comment: String = "", totalWeight: Double = 600) -> Training {
        Training(
            id: id, userId: 7, date: day(2026, 12, 7), sRPE: 7, time: 3600,
            totalWeight: totalWeight, maxWeight: 60, totalReps: 10, setsCount: 1,
            sessionLoad: 420,
            trainingDetails: [TrainingExercise(
                exerciseId: 12,
                sets: [ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90)]
            )],
            comment: comment
        )
    }
}
