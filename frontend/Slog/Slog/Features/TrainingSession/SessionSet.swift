import Foundation

/// Подход в текущей сессии (до сохранения на сервер).
struct SessionSet: Identifiable, Equatable {
    let id: UUID
    /// Кг, `0` — собственный вес.
    var weight: Double
    var reps: Int
    /// Секунды; заполняется при остановке таймера отдыха.
    var rest: Int
    var restTimerState: RestTimerState
    var isCompleted: Bool

    init(
        id: UUID = UUID(),
        weight: Double = 0,
        reps: Int = 0,
        rest: Int = 0,
        restTimerState: RestTimerState = .idle,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.weight = weight
        self.reps = reps
        self.rest = rest
        self.restTimerState = restTimerState
        self.isCompleted = isCompleted
    }

    /// Бэкенд не принимает `repetitions = 0`, поэтому такой подход не идёт ни в расчёт, ни в запрос.
    var isCounted: Bool { reps > 0 }
}
