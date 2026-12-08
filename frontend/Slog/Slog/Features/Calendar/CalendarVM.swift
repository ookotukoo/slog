import Foundation
import Observation

@Observable
@MainActor
final class CalendarVM {
    /// Тренировки видимой сетки (месяц + хвосты соседних месяцев).
    private(set) var state: ViewState<[Training]> = .idle
    /// Первое число отображаемого месяца, 00:00.
    private(set) var displayedMonth: Date
    /// Выбранный день → переход в DayDetail.
    var selectedDate: Date?
    /// Ошибка pull-to-refresh, когда на экране уже есть данные: сетку не прячем, показываем alert.
    var refreshError: AppError?

    let calendar: Calendar

    var grid: MonthGrid { MonthGrid(month: displayedMonth, calendar: calendar) }

    /// «Декабрь 2026» — standalone-форма месяца из локали календаря (им. падеж в русском).
    var monthTitle: String {
        let components = calendar.dateComponents([.month, .year], from: displayedMonth)
        let symbols = calendar.standaloneMonthSymbols
        guard let month = components.month, let year = components.year, symbols.indices.contains(month - 1) else {
            return ""
        }
        let name = symbols[month - 1]
        return name.prefix(1).uppercased(with: calendar.locale) + name.dropFirst() + " \(year)"
    }

    @ObservationIgnored private let service: any CalendarService
    @ObservationIgnored private let now: () -> Date
    // Кэш по месяцам: листание назад к уже открытому месяцу не ходит в сеть.
    @ObservationIgnored private var cache: [Date: [Training]] = [:]
    @ObservationIgnored private var countsByDay: [Date: Int] = [:]

    init(service: any CalendarService, calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        self.service = service
        self.calendar = calendar
        self.now = now
        self.displayedMonth = calendar.dateInterval(of: .month, for: now())?.start ?? calendar.startOfDay(for: now())
    }

    func load() async {
        if let cached = cache[displayedMonth] {
            apply(cached)
            return
        }
        await fetch(month: displayedMonth, showsLoading: true)
    }

    /// Pull-to-refresh: всегда идёт в сеть, кэш месяца перезаписывается.
    func refresh() async {
        await fetch(month: displayedMonth, showsLoading: !hasContent)
    }

    func retry() async {
        await fetch(month: displayedMonth, showsLoading: true)
    }

    func loadNextMonth() async {
        await showMonth(offset: 1)
    }

    func loadPreviousMonth() async {
        await showMonth(offset: -1)
    }

    func trainingCount(for date: Date) -> Int {
        countsByDay[calendar.startOfDay(for: date), default: 0]
    }

    func isToday(_ date: Date) -> Bool {
        calendar.isDate(date, inSameDayAs: now())
    }

    func select(_ date: Date) {
        selectedDate = calendar.startOfDay(for: date)
    }

    private var hasContent: Bool {
        switch state {
        case .loaded, .empty: return true
        case .idle, .loading, .error: return false
        }
    }

    private func showMonth(offset: Int) async {
        guard let month = calendar.date(byAdding: .month, value: offset, to: displayedMonth) else { return }
        displayedMonth = month
        await load()
    }

    private func fetch(month: Date, showsLoading: Bool) async {
        if showsLoading {
            countsByDay = [:]
            state = .loading
        }
        let grid = MonthGrid(month: month, calendar: calendar)
        do {
            let trainings = try await service.fetchTrainings(from: grid.firstDay, to: grid.lastDay)
            cache[month] = trainings
            // Пока шёл запрос, пользователь мог перелистнуть месяц — чужой ответ не показываем.
            guard month == displayedMonth else { return }
            apply(trainings)
        } catch is CancellationError {
            return
        } catch {
            guard month == displayedMonth else { return }
            let appError = error as? AppError ?? .unknown
            if showsLoading {
                state = .error(appError)
            } else {
                refreshError = appError
            }
        }
    }

    private func apply(_ trainings: [Training]) {
        countsByDay = Dictionary(grouping: trainings) { calendar.startOfDay(for: $0.date) }
            .mapValues(\.count)
        state = trainings.isEmpty ? .empty : .loaded(trainings)
    }
}
