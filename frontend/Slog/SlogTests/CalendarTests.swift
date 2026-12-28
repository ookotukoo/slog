import Foundation
import Testing
@testable import Slog

// MARK: - CalendarVM

@MainActor
struct CalendarVMTests {

    @Test func loadSuccessSetsLoadedAndRequestsVisibleGridRange() async {
        let trainings = [Training.fixture(id: 1, date: day(2026, 12, 3))]
        let service = StubCalendarService(results: [.success(trainings)])
        let vm = makeVM(service: service, now: day(2026, 12, 15))

        #expect(vm.state == .idle)
        await vm.load()

        #expect(vm.state == .loaded(trainings))
        // Декабрь 2026 начинается во вторник: сетка с понедельника 30 ноября, 42 дня.
        #expect(await service.requests == [StubCalendarService.Range(from: day(2026, 11, 30), to: day(2027, 1, 10))])
    }

    @Test func emptyResponseSetsEmpty() async {
        let vm = makeVM(service: StubCalendarService(results: [.success([])]))

        await vm.load()

        #expect(vm.state == .empty)
    }

    @Test func errorThenRetryLoads() async {
        let trainings = [Training.fixture(id: 1, date: day(2026, 12, 3))]
        let service = StubCalendarService(results: [.failure(.network), .success(trainings)])
        let vm = makeVM(service: service)

        await vm.load()
        #expect(vm.state == .error(.network))

        await vm.retry()
        #expect(vm.state == .loaded(trainings))
        #expect(await service.requests.count == 2)
    }

    @Test func refreshFailureKeepsLoadedGridAndShowsAlert() async {
        let trainings = [Training.fixture(id: 1, date: day(2026, 12, 3))]
        let service = StubCalendarService(results: [.success(trainings), .failure(.server(""))])
        let vm = makeVM(service: service)

        await vm.load()
        await vm.refresh()

        #expect(vm.state == .loaded(trainings))
        #expect(vm.refreshError == .server(""))
    }

    @Test func trainingCountGroupsByLocalDay() async {
        let calendar = Self.calendar
        let lateEvening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 23, minute: 59))!
        let trainings = [
            Training.fixture(id: 1, date: day(2026, 12, 3)),
            Training.fixture(id: 2, date: lateEvening),
            Training.fixture(id: 3, date: day(2026, 12, 4)),
            // Хвост следующего месяца в сетке тоже подсвечивается.
            Training.fixture(id: 4, date: day(2027, 1, 2))
        ]
        let vm = makeVM(service: StubCalendarService(results: [.success(trainings)]))

        await vm.load()

        #expect(vm.trainingCount(for: day(2026, 12, 3)) == 2)
        #expect(vm.trainingCount(for: lateEvening) == 2)
        #expect(vm.trainingCount(for: calendar.date(byAdding: .minute, value: 1, to: lateEvening)!) == 1)
        #expect(vm.trainingCount(for: day(2026, 12, 5)) == 0)
        #expect(vm.trainingCount(for: day(2027, 1, 2)) == 1)
    }

    @Test func previousMonthFromJanuaryGoesToDecemberOfPreviousYear() async {
        let service = StubCalendarService(results: [.success([]), .success([])])
        let vm = makeVM(service: service, now: day(2026, 1, 20))
        await vm.load()
        #expect(vm.displayedMonth == day(2026, 1, 1))

        await vm.loadPreviousMonth()

        #expect(vm.displayedMonth == day(2025, 12, 1))
        #expect(vm.monthTitle == "Декабрь 2025")
        // Декабрь 2025 начинается в понедельник — хвоста ноября нет.
        #expect(await service.requests.last == StubCalendarService.Range(from: day(2025, 12, 1), to: day(2026, 1, 11)))
    }

    @Test func nextMonthFromDecemberGoesToJanuaryOfNextYear() async {
        let service = StubCalendarService(results: [.success([]), .success([])])
        let vm = makeVM(service: service, now: day(2026, 12, 31))
        await vm.load()
        #expect(vm.monthTitle == "Декабрь 2026")

        await vm.loadNextMonth()

        #expect(vm.displayedMonth == day(2027, 1, 1))
        #expect(vm.monthTitle == "Январь 2027")
    }

    @Test func returningToLoadedMonthUsesCache() async {
        let december = [Training.fixture(id: 1, date: day(2026, 12, 3))]
        let service = StubCalendarService(results: [.success(december), .success([])])
        let vm = makeVM(service: service)

        await vm.load()
        await vm.loadNextMonth()
        #expect(vm.state == .empty)
        #expect(vm.trainingCount(for: day(2026, 12, 3)) == 0)

        await vm.loadPreviousMonth()

        #expect(vm.state == .loaded(december))
        #expect(vm.trainingCount(for: day(2026, 12, 3)) == 1)
        #expect(await service.requests.count == 2)
    }

    @Test func selectAndTodayUseLocalDay() {
        let vm = makeVM(service: StubCalendarService(results: []), now: day(2026, 12, 15))
        let noon = Self.calendar.date(byAdding: .hour, value: 12, to: day(2026, 12, 15))!

        vm.select(noon)

        #expect(vm.selectedDate == day(2026, 12, 15))
        #expect(vm.isToday(noon))
        #expect(!vm.isToday(day(2026, 12, 16)))
    }

    @Test func refreshCurrentMonthAfterDeletionRemovesDot() async {
        let kept = Training.fixture(id: 1, date: day(2026, 12, 3))
        let deleted = Training.fixture(id: 2, date: day(2026, 12, 7))
        // Второй ответ — состояние сервера после удаления тренировки в DayDetail.
        let service = StubCalendarService(results: [.success([kept, deleted]), .success([kept])])
        let vm = makeVM(service: service)
        await vm.load()
        #expect(vm.trainingCount(for: day(2026, 12, 7)) == 1)

        await vm.refreshCurrentMonth()

        #expect(vm.state == .loaded([kept]))
        #expect(vm.trainingCount(for: day(2026, 12, 7)) == 0)
        #expect(vm.trainingCount(for: day(2026, 12, 3)) == 1)
        #expect(await service.requests.count == 2)
    }

    @Test func refreshCurrentMonthUpdatesCache() async {
        let kept = Training.fixture(id: 1, date: day(2026, 12, 3))
        let deleted = Training.fixture(id: 2, date: day(2026, 12, 7))
        let service = StubCalendarService(results: [.success([kept, deleted]), .success([kept]), .success([])])
        let vm = makeVM(service: service)
        await vm.load()
        await vm.refreshCurrentMonth()

        await vm.loadNextMonth()
        await vm.loadPreviousMonth()

        // Возврат к декабрю идёт из кэша — и кэш уже без удалённой тренировки.
        #expect(vm.state == .loaded([kept]))
        #expect(vm.trainingCount(for: day(2026, 12, 7)) == 0)
        #expect(await service.requests.count == 3)
    }

    @Test func refreshCurrentMonthFailureKeepsDataSilently() async {
        let trainings = [Training.fixture(id: 1, date: day(2026, 12, 3))]
        let service = StubCalendarService(results: [.success(trainings), .failure(.network)])
        let vm = makeVM(service: service)
        await vm.load()

        await vm.refreshCurrentMonth()

        #expect(vm.state == .loaded(trainings))
        #expect(vm.trainingCount(for: day(2026, 12, 3)) == 1)
        #expect(vm.refreshError == nil)
    }

    @Test func refreshCurrentMonthFromEmptyGoesToNetwork() async {
        let created = [Training.fixture(id: 1, date: day(2026, 12, 3))]
        let service = StubCalendarService(results: [.success([]), .success(created)])
        let vm = makeVM(service: service)
        await vm.load()
        #expect(vm.state == .empty)

        await vm.refreshCurrentMonth()

        #expect(vm.state == .loaded(created))
        #expect(await service.requests.count == 2)
    }

    @Test func refreshCurrentMonthFromErrorLoadsLikeLoad() async {
        let trainings = [Training.fixture(id: 1, date: day(2026, 12, 3))]
        let service = StubCalendarService(results: [.failure(.network), .success(trainings)])
        let vm = makeVM(service: service)
        await vm.load()
        #expect(vm.state == .error(.network))

        await vm.refreshCurrentMonth()

        #expect(vm.state == .loaded(trainings))
    }

    @Test func refreshCurrentMonthFromErrorFailureShowsError() async {
        let service = StubCalendarService(results: [.failure(.network), .failure(.server(""))])
        let vm = makeVM(service: service)
        await vm.load()

        await vm.refreshCurrentMonth()

        // Сетки нет — молчать нечего, как и у обычной load().
        #expect(vm.state == .error(.server("")))
        #expect(vm.refreshError == nil)
    }

    private func makeVM(service: StubCalendarService, now: Date? = nil) -> CalendarVM {
        let current = now ?? day(2026, 12, 15)
        return CalendarVM(service: service, calendar: Self.calendar, now: { current })
    }

    static let calendar = makeCalendar(locale: "ru_RU", firstWeekday: 2)
}

// MARK: - MonthGrid

struct MonthGridTests {

    @Test func monthStartingOnSundayWithMondayFirst() {
        // 1 февраля 2026 — воскресенье.
        let grid = MonthGrid(month: day(2026, 2, 10), calendar: makeCalendar(locale: "ru_RU", firstWeekday: 2))

        #expect(grid.month == day(2026, 2, 1))
        #expect(grid.days.count == 42)
        #expect(grid.firstDay == day(2026, 1, 26))
        #expect(grid.days.prefix(6).allSatisfy { !$0.isInMonth })
        #expect(grid.days[6] == MonthGrid.Day(date: day(2026, 2, 1), isInMonth: true))
        #expect(grid.days.filter(\.isInMonth).count == 28)
        #expect(grid.weekdaySymbols.first?.lowercased() == "пн")
        #expect(grid.weekdaySymbols.last?.lowercased() == "вс")
    }

    @Test func monthStartingOnSundayWithSundayFirst() {
        let grid = MonthGrid(month: day(2026, 2, 1), calendar: makeCalendar(locale: "en_US", firstWeekday: 1))

        #expect(grid.firstDay == day(2026, 2, 1))
        #expect(grid.days[0].isInMonth)
        #expect(grid.lastDay == day(2026, 3, 14))
        #expect(grid.weekdaySymbols == ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"])
    }

    @Test func monthStartingOnMondayWithMondayFirst() {
        // 1 июня 2026 — понедельник.
        let grid = MonthGrid(month: day(2026, 6, 1), calendar: makeCalendar(locale: "ru_RU", firstWeekday: 2))

        #expect(grid.firstDay == day(2026, 6, 1))
        #expect(grid.days.filter(\.isInMonth).count == 30)
        #expect(grid.lastDay == day(2026, 7, 12))
        #expect(!grid.days[30].isInMonth)
    }

    @Test func monthStartingOnMondayWithSundayFirst() {
        let grid = MonthGrid(month: day(2026, 6, 1), calendar: makeCalendar(locale: "en_US", firstWeekday: 1))

        #expect(grid.firstDay == day(2026, 5, 31))
        #expect(!grid.days[0].isInMonth)
        #expect(grid.days[1].date == day(2026, 6, 1))
    }

    @Test func weekdaySymbolsFollowFirstWeekday() {
        let calendar = makeCalendar(locale: "ru_RU", firstWeekday: 2)
        let grid = MonthGrid(month: day(2026, 6, 1), calendar: calendar)
        let symbols = calendar.shortWeekdaySymbols

        #expect(grid.weekdaySymbols == Array(symbols[1...] + symbols[..<1]))
    }
}

// MARK: - AppLocale / AppCalendar

/// Не зависят от языка симулятора: русские ожидания — с явной локалью ru_RU.
@MainActor
struct AppLocaleCalendarTests {

    @Test func appLocaleFollowsSystemAndCalendarIsGregorianWithMondayFirst() {
        #expect(AppLocale.current == Locale.current)
        #expect(AppCalendar.current.identifier == .gregorian)
        #expect(AppCalendar.current.locale == AppLocale.current)
        #expect(AppCalendar.current.firstWeekday == 2)
    }

    @Test func russianVMMonthTitle() async {
        let vm = CalendarVM(service: StubCalendarService(results: []), calendar: Self.russianCalendar, now: { day(2026, 12, 15) })

        #expect(vm.monthTitle == "Декабрь 2026")
        await vm.loadNextMonth()
        #expect(vm.monthTitle == "Январь 2027")
    }

    @Test func russianVMWeekdaysFromMonday() {
        let vm = CalendarVM(service: StubCalendarService(results: []), calendar: Self.russianCalendar, now: { day(2026, 12, 15) })
        let symbols = vm.grid.weekdaySymbols.map { $0.lowercased(with: Locale(identifier: "ru_RU")) }

        #expect(symbols == ["пн", "вт", "ср", "чт", "пт", "сб", "вс"])
        // 1 декабря 2026 — вторник: сетка начинается с понедельника 30 ноября.
        #expect(vm.grid.firstDay == day(2026, 11, 30))
    }

    /// `CalendarDayCell` строит VoiceOver-метку через этот хелпер.
    @Test func dayCellAccessibilityDateIsRussian() {
        #expect(DayTitleFormatter.dayMonth(from: day(2026, 12, 3), locale: Locale(identifier: "ru_RU")) == "3 декабря")
    }

    /// Как AppCalendar, но с русской локалью — чтобы не зависеть от языка симулятора.
    static let russianCalendar: Calendar = {
        var calendar = AppCalendar.current
        calendar.locale = Locale(identifier: "ru_RU")
        return calendar
    }()
}

// MARK: - LiveCalendarService

struct CalendarServiceTests {

    @Test func trainingsRequestMatchesContract() {
        let request = LiveCalendarService.trainingsRequest(from: day(2026, 11, 30), to: day(2027, 1, 10))

        #expect(request.method == .get)
        #expect(request.path == "/calendar/")
        #expect(request.query == [
            URLQueryItem(name: "date_from", value: "2026-11-30"),
            URLQueryItem(name: "date_to", value: "2027-01-10")
        ])
        #expect(request.requiresAuth)
    }

    @Test func decodesCalendarListResponse() throws {
        let json = """
        [{"id": 5, "user_id": 7, "date": "2026-12-03", "sRPE": 7, "time": 3600,
          "total_weight": 600, "max_weight": 60, "total_reps": 10, "sets_count": 1,
          "session_load": 420, "comment": "",
          "training_details": [{"exercise_id": 12,
            "sets": [{"approach_number": 1, "weight": 60, "repetitions": 10, "rest": 90}],
            "total_weight_exercise": 600, "max_weight_exercise": 60,
            "total_reps_exercise": 10, "sets_count_exercise": 1}]}]
        """

        let trainings = try JSONCoding.makeDecoder().decode([Training].self, from: Data(json.utf8))

        #expect(trainings.map(\.id) == [5])
        let calendar = makeCalendar(locale: "ru_RU", firstWeekday: 2)
        #expect(calendar.isDate(trainings[0].date, inSameDayAs: day(2026, 12, 3)))
    }
}

// MARK: - Helpers

/// Таймзона — текущая: так же трактует `YYYY-MM-DD` `JSONCoding` (контракт: дата без таймзоны).
private func makeCalendar(locale: String, firstWeekday: Int) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: locale)
    calendar.timeZone = .current
    calendar.firstWeekday = firstWeekday
    return calendar
}

private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    return calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

private actor StubCalendarService: CalendarService {
    struct Range: Equatable, Sendable {
        let from: Date
        let to: Date
    }

    private var results: [Result<[Training], AppError>]
    private(set) var requests: [Range] = []

    init(results: [Result<[Training], AppError>]) {
        self.results = results
    }

    func fetchTrainings(from: Date, to: Date) async throws -> [Training] {
        requests.append(Range(from: from, to: to))
        guard !results.isEmpty else { throw AppError.unknown }
        return try results.removeFirst().get()
    }
}

private extension Training {
    static func fixture(id: Int, date: Date) -> Training {
        Training(
            id: id, userId: 7, date: date, sRPE: 7, time: 3600,
            totalWeight: 600, maxWeight: 60, totalReps: 10, setsCount: 1,
            sessionLoad: 420, trainingDetails: [], comment: ""
        )
    }
}
