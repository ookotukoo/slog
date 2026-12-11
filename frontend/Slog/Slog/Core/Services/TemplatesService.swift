import Foundation

/// Только чтение шаблонов: выбор шаблона для тренировки. Создание/изменение/удаление — Task 11.
nonisolated protocol TemplatesService: Sendable {
    /// `GET /user/trainingtemplates/` — краткий список `{id, name}`; 404 «нет шаблонов» → `[]` (контракт п. 3.2, 5).
    func list() async throws -> [TrainingTemplateSummary]
    /// `GET /trainingtemplate/all/` — шаблоны с `details`; 404 → `[]` (контракт п. 3.2, 18).
    /// Ручки `GET /trainingtemplate/{id}/` нет, поэтому детали берутся только отсюда.
    func all() async throws -> [TrainingTemplate]
}

nonisolated struct LiveTemplatesService: TemplatesService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func list() async throws -> [TrainingTemplateSummary] {
        do {
            return try await client.send(Self.listRequest)
        } catch AppError.notFound {
            return []
        }
    }

    func all() async throws -> [TrainingTemplate] {
        do {
            return try await client.send(Self.allRequest)
        } catch AppError.notFound {
            return []
        }
    }

    static let listRequest = Request<[TrainingTemplateSummary]>(.get, "/user/trainingtemplates/")
    static let allRequest = Request<[TrainingTemplate]>(.get, "/trainingtemplate/all/")
}
