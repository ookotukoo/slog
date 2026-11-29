import Foundation
import os

nonisolated struct AppConfig: Sendable, Equatable {
    static let baseURLKey = "SLOG_API_BASE_URL"
    static let portKey = "SLOG_API_PORT"
    static let defaultBaseURL = URL(string: "http://localhost:8000")!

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
