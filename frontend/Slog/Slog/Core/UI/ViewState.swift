import Foundation

/// Каноническое состояние экрана со списком/данными.
enum ViewState<T> {
    case idle
    case loading
    case loaded(T)
    case empty
    case error(AppError)
}

extension ViewState: Equatable where T: Equatable {}
