import Foundation

nonisolated enum AppError: Error, Sendable, Equatable {
    case network
    case unauthorized
    /// 404 — сервисы списков трактуют его как empty state (контракт, п. 5).
    case notFound(String)
    case validation(String)
    case server(String)
    case decoding
    case unknown

    var message: String {
        switch self {
        case .network:
            return "Нет соединения с сервером. Проверьте интернет и попробуйте ещё раз."
        case .unauthorized:
            return "Сессия истекла. Войдите снова."
        case .notFound(let text):
            return text.isEmpty ? "Данные не найдены." : text
        case .validation(let text):
            return text.isEmpty ? "Проверьте введённые данные." : text
        case .server(let text):
            return text.isEmpty ? "Ошибка сервера. Попробуйте позже." : text
        case .decoding:
            return "Не удалось обработать ответ сервера."
        case .unknown:
            return "Что-то пошло не так. Попробуйте ещё раз."
        }
    }
}

nonisolated extension AppError: LocalizedError {
    var errorDescription: String? { message }
}
