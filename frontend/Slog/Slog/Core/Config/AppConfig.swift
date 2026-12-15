import Foundation
import os

nonisolated struct AppConfig: Sendable, Equatable {
    static let baseURLKey = "SLOG_API_BASE_URL"
    static let portKey = "SLOG_API_PORT"
    static let defaultBaseURL = URL(string: "http://192.168.0.103:8000")!

    // MARK: - Тренировки

    /// Короче этого — в шите сохранения показываем пикер длительности с предупреждением.
    static let shortTrainingThresholdMinutes = 10
    /// Бэкенд считает `session_load = sRPE × (time // 60)`: меньше минуты даёт 0 и ответ 500.
    static let minimumTrainingSeconds = 60

    // MARK: - Аналитика

    /// Период графиков: от «сегодня − N дней» до сегодня включительно.
    static let analyticsPeriodDays = 28
    /// |наклон e1RM| не больше порога (%/нед) — сила стоит на месте.
    static let plateauE1RMThresholdPctPerWeek = 0.5
    /// Наклон session_load выше порога (%/нед) при стоящем e1RM — плато, а не стагнация.
    static let plateauLoadThresholdPctPerWeek = 1.0
    /// Меньше точек e1RM — тренд не считаем надёжным.
    static let minDataPointsForTrend = 4
    /// Ниже — линия плохо объясняет разброс, вывод о тренде не делаем.
    static let minRSquaredForTrend = 0.2

    // MARK: - Heatmap

    /// Пороги нагрузки группы мышц (AU) из документации бэкенда: ниже первого — серый, дальше синий, зелёный, красный.
    static let heatmapLightThreshold = 5
    static let heatmapMediumThreshold = 10
    static let heatmapHighThreshold = 20

    // MARK: - TrafficLight

    /// Пороги ACWR: бэкенд отдаёт только число (контракт п. 26), зоны — стандартные из литературы
    /// (Gabbett, 2016). Нижняя граница зоны включается, верхняя нет.
    /// Ниже — нагрузка упала относительно привычной (недогруз).
    static let acwrUndertrainedThreshold = 0.8
    /// `[0.8, 1.3)` — «sweet spot», минимальный риск травмы.
    static let acwrOptimalUpperThreshold = 1.3
    /// `[1.3, 1.5)` — осторожно; от 1.5 — высокий риск.
    static let acwrCautionUpperThreshold = 1.5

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
