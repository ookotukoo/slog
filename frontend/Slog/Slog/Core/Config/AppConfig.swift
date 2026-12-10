import Foundation
import os

nonisolated struct AppConfig: Sendable, Equatable {
    static let baseURLKey = "SLOG_API_BASE_URL"
    static let portKey = "SLOG_API_PORT"
    static let defaultBaseURL = URL(string: "http://localhost:8000")!

    // MARK: - Тренировки

    /// Короче этого — в шите сохранения показываем пикер длительности с предупреждением.
    static let shortTrainingThresholdMinutes = 10
    /// Бэкенд считает `session_load = sRPE × (time // 60)`: меньше минуты даёт 0 и ответ 500.
    static let minimumTrainingSeconds = 60

    let baseURL: URL

    static let current = AppConfig(infoDictionary: Bundle.main.infoDictionary ?? [:])

    init(baseURL: URL) {
        self.baseURL = baseURL
    }

    /// Хост берётся из `SLOG_API_BASE_URL`, порт из `SLOG_API_PORT` (перекрывает порт в URL).
    init(infoDictionary: [String: Any]) {
        let rawURL = (infoDictionary[Self.baseURLKey] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rawPort = (infoDictionary[Self.portKey] as? String)
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }

        guard let rawURL, !rawURL.isEmpty, var components = URLComponents(string: rawURL),
              components.scheme != nil, components.host != nil else {
            #if !DEBUG
            Logger.config.error("\(Self.baseURLKey, privacy: .public) не задан в Info.plist, используется значение по умолчанию")
            #endif
            self.baseURL = Self.defaultBaseURL
            return
        }
        if let rawPort {
            components.port = rawPort
        }
        self.baseURL = components.url ?? Self.defaultBaseURL
    }
}
