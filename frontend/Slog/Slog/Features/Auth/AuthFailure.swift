import Foundation

/// Ошибка входа/регистрации для показа пользователю.
nonisolated enum AuthFailure: Error, Sendable, Equatable {
    /// 401 от `POST /signin/` — это неверная пара логин/пароль, а не истёкшая сессия.
    case invalidCredentials
    case app(AppError)

    init(_ error: Error) {
        switch error {
        case let failure as AuthFailure:
            self = failure
        case let appError as AppError:
            self = .app(appError)
        default:
            self = .app(.unknown)
        }
    }

    var message: String {
        switch self {
        case .invalidCredentials:
            return String(localized: "auth.login.error.invalid_credentials")
        case .app(let error):
            return error.message
        }
    }
}
