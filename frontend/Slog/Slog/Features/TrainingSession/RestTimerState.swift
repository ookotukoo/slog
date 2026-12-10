import Foundation

/// Таймер отдыха после подхода: стартует тапом по галочке, останавливается тапом по себе.
enum RestTimerState: Equatable {
    case idle
    case running(startedAt: Date)
    case stopped(seconds: Int)
}
