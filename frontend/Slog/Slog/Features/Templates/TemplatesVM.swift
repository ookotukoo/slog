import Foundation
import Observation

/// Список шаблонов. Данные — из `GET /trainingtemplate/all/`: краткий `list()` не отдаёт `details`,
/// а счётчик упражнений в строке нужен сразу, поэтому один запрос вместо двух.
@Observable
@MainActor
final class TemplatesVM {
    private(set) var state: ViewState<[TrainingTemplateSummary]> = .idle
    private(set) var isDeleting = false
    var refreshError: AppError?
    var deleteError: AppError?
    /// Шаблон, для которого показан алерт подтверждения удаления.
    var pendingDeletion: TrainingTemplateSummary?

    @ObservationIgnored private let service: any TemplatesService
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let warning: @MainActor () -> Void
    private var exerciseCounts: [Int: Int] = [:]

    init(
        service: any TemplatesService,
        locale: Locale = AppLocale.current,
        warning: @escaping @MainActor () -> Void = { HapticEngine.warning() }
    ) {
        self.service = service
        self.locale = locale
        self.warning = warning
    }

    var templatesService: any TemplatesService { service }

    func exerciseCount(for id: Int) -> Int {
        exerciseCounts[id] ?? 0
    }

    func load() async {
        state = .loading
        do {
            apply(try await service.all())
        } catch is CancellationError {
        } catch {
            state = .error(error as? AppError ?? .unknown)
        }
    }

    /// Тихое обновление: без loading, при ошибке список остаётся на экране.
    func refresh() async {
        guard hasContent else {
            await load()
            return
        }
        do {
            apply(try await service.all())
        } catch is CancellationError {
        } catch {
            refreshError = error as? AppError ?? .unknown
        }
    }

    func requestDelete(_ template: TrainingTemplateSummary) {
        pendingDeletion = template
    }

    @discardableResult
    func delete(template: TrainingTemplateSummary) async -> Bool {
        guard !isDeleting else { return false }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await service.delete(id: template.id)
        } catch is CancellationError {
            return false
        } catch {
            deleteError = error as? AppError ?? .unknown
            return false
        }
        warning()
        // Строка исчезает сразу, даже если следующий refresh не дойдёт до сервера.
        if case .loaded(let templates) = state {
            let remaining = templates.filter { $0.id != template.id }
            state = remaining.isEmpty ? .empty : .loaded(remaining)
        }
        await refresh()
        return true
    }

    // MARK: - Private

    private var hasContent: Bool {
        switch state {
        case .loaded, .empty: return true
        case .idle, .loading, .error: return false
        }
    }

    private func apply(_ templates: [TrainingTemplate]) {
        exerciseCounts = Dictionary(templates.map { ($0.id, $0.details.count) }) { first, _ in first }
        let summaries = templates
            .map { TrainingTemplateSummary(id: $0.id, name: $0.name) }
            .sorted { lhs, rhs in
                let order = lhs.name.compare(rhs.name, options: .caseInsensitive, locale: locale)
                return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
            }
        state = summaries.isEmpty ? .empty : .loaded(summaries)
    }
}
