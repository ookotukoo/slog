import Foundation

/// Что показывать в строке подхода на месте отдыха.
enum RestControl: Equatable {
    /// Кнопка «подход выполнен», запускает таймер.
    case start
    case running
    /// Значение ММ:СС, тап открывает ввод. Обратно к `start` не возвращается.
    case field
}

/// Таймер отдыха после подхода: стартует тапом по галочке, останавливается тапом по себе.
enum RestTimerState: Equatable {
    case idle
    case running(startedAt: Date)
    case stopped(seconds: Int)
}
