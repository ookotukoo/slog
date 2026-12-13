import Foundation
import Observation
import os

@Observable
@MainActor
final class HeatmapVM {
    private(set) var state: ViewState<[MuscleGroupLoad]> = .idle

    @ObservationIgnored private let service: any HeatmapService
    @ObservationIgnored private let locale: Locale

    init(service: any HeatmapService, locale: Locale = AppLocale.current) {
        self.service = service
        self.locale = locale
    }

    func load() async {
        state = .loading
        do {
            apply(try await service.fetchMuscleGroupLoad())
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
            apply(try await service.fetchMuscleGroupLoad())
        } catch {
            let message = (error as? AppError ?? .unknown).message
            Logger.network.info("Обновление тепловой карты не удалось: \(message, privacy: .public)")
        }
    }

    nonisolated static func colorLevel(for load: Double) -> HeatmapColorLevel {
        HeatmapColorLevel(load: load)
    }

    private func apply(_ groups: [MuscleGroupLoad]) {
        state = groups.isEmpty ? .empty : .loaded(sorted(groups))
    }

    // Порядок ответа бэкенд не гарантирует (контракт §5); при равной нагрузке — по имени, чтобы сетка не прыгала.
    private func sorted(_ groups: [MuscleGroupLoad]) -> [MuscleGroupLoad] {
        groups.sorted { lhs, rhs in
            if lhs.coefficient != rhs.coefficient {
                return lhs.coefficient > rhs.coefficient
            }
            return lhs.name.compare(rhs.name, locale: locale) == .orderedAscending
        }
    }
}
