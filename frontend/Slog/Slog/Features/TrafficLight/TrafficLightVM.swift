import Foundation
import Observation
import os

/// Один VM на экран и баннер: баннер читает те же данные, логики уровня в нём нет.
@Observable
@MainActor
final class TrafficLightVM {
    /// `.empty` — нет данных для расчёта ACWR.
    private(set) var state: ViewState<TrafficLightData> = .idle

    @ObservationIgnored private let service: any TrafficLightService
    @ObservationIgnored private let locale: Locale

    init(service: any TrafficLightService, locale: Locale = AppLocale.current) {
        self.service = service
        self.locale = locale
    }

    var level: TrafficLightLevel {
        guard case .loaded(let data) = state else { return .noData }
        return data.level
    }

    var ratioText: String {
        guard case .loaded(let data) = state, let ratio = data.ratio else { return "—" }
        return TrafficLightFormat.ratio(ratio, locale: locale)
    }

    /// ACWR — про состояние перед тренировкой, которая идёт сейчас: новая на сегодня (таймер идёт).
    /// Прошлая дата и редактирование — не про текущее состояние.
    nonisolated static func isLiveTraining(mode: ActiveTrainingVM.Mode, startTime: Date?) -> Bool {
        mode == .create && startTime != nil
    }

    /// Баннер — только для тренировки, которая идёт сейчас, и только с реальным уровнем:
    /// ошибка или нет данных — баннера нет, тренировка работает как обычно.
    func showsBanner(isLiveTraining: Bool) -> Bool {
        isLiveTraining && level != .noData
    }

    func load() async {
        state = .loading
        do {
            apply(try await service.fetchTrafficLight())
        } catch {
            state = .error(error as? AppError ?? .unknown)
        }
    }

    func retry() async {
        await load()
    }

    /// Pull-to-refresh: данные на экране не прячутся, ошибка только в лог.
    func refresh() async {
        switch state {
        case .loaded, .empty:
            break
        case .idle, .loading, .error:
            await load()
            return
        }
        do {
            apply(try await service.fetchTrafficLight())
        } catch {
            let message = (error as? AppError ?? .unknown).message
            Logger.network.info("Обновление светофора нагрузки не удалось: \(message, privacy: .public)")
        }
    }

    private func apply(_ data: TrafficLightData) {
        state = data.ratio == nil ? .empty : .loaded(data)
    }
}
