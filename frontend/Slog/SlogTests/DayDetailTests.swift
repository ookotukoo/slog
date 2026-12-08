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
        #expect(vm.exerciseName(for: 99) == "Упражнение №99")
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

    @Test func defaultTitleIsRussian() {
        let vm = DayDetailVM(date: day(2026, 12, 8), service: StubDayDetailService(fetchResults: []))

        #expect(vm.title == "8 декабря 2026, вторник")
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

    /// Дефолты берут `AppLocale`, а не системную локаль симулятора.
    @Test func defaultLocaleIsRussian() {
        #expect(DayTitleFormatter().string(from: day(2026, 12, 8)) == "8 декабря 2026, вторник")
        #expect(DayTitleFormatter().string(from: day(2027, 1, 4)) == "4 января 2027, понедельник")
    }

    /// Заголовок навбара DayDetailView и VoiceOver-метка ячейки календаря.
    @Test func dayMonthIsRussianByDefault() {
        #expect(DayTitleFormatter.dayMonth(from: day(2026, 12, 8)) == "8 декабря")
        #expect(DayTitleFormatter.dayMonth(from: day(2027, 1, 1)) == "1 января")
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

    @Test func weightUsesLocaleDecimalSeparator() {
        #expect(TrainingFormat.weight(62.5, locale: Locale(identifier: "ru_RU")) == "62,5 кг")
        #expect(TrainingFormat.weight(600, locale: Locale(identifier: "ru_RU")) == "600 кг")
        #expect(TrainingFormat.weight(62.5, locale: Locale(identifier: "en_US")) == "62.5 кг")
    }

    @Test func defaultsUseRussianLocale() {
        #expect(TrainingFormat.weight(62.5) == "62,5 кг")
        #expect(TrainingFormat.weight(2.25) == "2,25 кг")
        // Точный вид сокращений задаёт ICU — проверяем, что единицы русские.
        let duration = TrainingFormat.duration(seconds: 3_900)
        #expect(duration.contains("ч"))
        #expect(duration.contains("мин"))
    }
}

// MARK: - Helpers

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
    static func fixture(id: Int) -> Training {
        Training(
            id: id, userId: 7, date: day(2026, 12, 7), sRPE: 7, time: 3600,
            totalWeight: 600, maxWeight: 60, totalReps: 10, setsCount: 1,
            sessionLoad: 420,
            trainingDetails: [TrainingExercise(
                exerciseId: 12,
                sets: [ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90)]
            )],
            comment: ""
        )
    }
}
