import SwiftUI

/// Зона ACWR. Пороги — `AppConfig` (бэкенд отдаёт только число, контракт п. 26).
enum TrafficLightLevel: Equatable, CaseIterable {
    case undertrained
    case optimal
    case caution
    case highRisk
    case noData

    /// Нижняя граница зоны включается, верхняя нет: `[0, 0.8)`, `[0.8, 1.3)`, `[1.3, 1.5)`, `[1.5, ∞)`.
    nonisolated static func from(ratio: Double) -> TrafficLightLevel {
        switch ratio {
        case AppConfig.acwrCautionUpperThreshold...:
            .highRisk
        case AppConfig.acwrOptimalUpperThreshold...:
            .caution
        case AppConfig.acwrUndertrainedThreshold...:
            .optimal
        default:
            .undertrained
        }
    }

    var color: Color {
        switch self {
        case .undertrained: .blue
        case .optimal: .green
        case .caution: .yellow
        case .highRisk: .red
        case .noData: .gray
        }
    }

    var systemImage: String {
        switch self {
        case .undertrained: "arrow.down.circle.fill"
        case .optimal: "checkmark.circle.fill"
        case .caution: "exclamationmark.triangle.fill"
        case .highRisk: "exclamationmark.octagon.fill"
        case .noData: "questionmark.circle"
        }
    }

    var title: String {
        switch self {
        case .undertrained: "Недостаточно нагрузки"
        case .optimal: "Оптимально"
        case .caution: "Осторожно"
        case .highRisk: "Высокий риск"
        case .noData: "Недостаточно данных"
        }
    }

    /// Диапазон ACWR зоны — показываем, чтобы было видно, почему уровень именно такой.
    func range(locale: Locale = AppLocale.current) -> String? {
        let low = TrafficLightFormat.ratio(AppConfig.acwrUndertrainedThreshold, locale: locale)
        let optimalUpper = TrafficLightFormat.ratio(AppConfig.acwrOptimalUpperThreshold, locale: locale)
        let cautionUpper = TrafficLightFormat.ratio(AppConfig.acwrCautionUpperThreshold, locale: locale)
        switch self {
        case .undertrained: return "меньше \(low)"
        case .optimal: return "от \(low) до \(optimalUpper)"
        case .caution: return "от \(optimalUpper) до \(cautionUpper)"
        case .highRisk: return "\(cautionUpper) и выше"
        case .noData: return nil
        }
    }

    var explanation: String {
        switch self {
        case .undertrained:
            "Последняя неделя заметно легче привычной. Организм теряет адаптацию, и резкий возврат к прежнему объёму повышает риск травмы."
        case .optimal:
            "Нагрузка за неделю соответствует привычной. Это зона наименьшего риска травмы."
        case .caution:
            "Нагрузка за неделю заметно выше привычной. Риск травмы начинает расти."
        case .highRisk:
            "Нагрузка за неделю резко выросла относительно привычной. Риск травмы высокий."
        case .noData:
            "Нет тренировок за последние 4 недели — отношение не считается."
        }
    }

    var recommendation: String {
        switch self {
        case .undertrained:
            "Добавляйте объём постепенно — примерно на 10–15% в неделю, без резких скачков."
        case .optimal:
            "Продолжайте в том же духе и повышайте нагрузку плавно."
        case .caution:
            "Не наращивайте объём на этой неделе, следите за самочувствием и восстановлением."
        case .highRisk:
            "Снизьте нагрузку на ближайших тренировках примерно на 20–30%: меньше подходов или меньший вес."
        case .noData:
            "Записывайте тренировки — оценка появится, когда накопится история."
        }
    }
}
