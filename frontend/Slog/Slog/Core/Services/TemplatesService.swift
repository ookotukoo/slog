import Foundation

/// Шаблоны тренировок: выбор для тренировки (Task 10) и управление (Task 11).
nonisolated protocol TemplatesService: Sendable {
    /// `GET /user/trainingtemplates/` — краткий список `{id, name}`; 404 «нет шаблонов» → `[]` (контракт п. 3.2, 5).
    func list() async throws -> [TrainingTemplateSummary]
    /// `GET /trainingtemplate/all/` — шаблоны с `details`; 404 → `[]` (контракт п. 3.2, 18).
    /// Ручки `GET /trainingtemplate/{id}/` нет, поэтому детали берутся только отсюда.
    func all() async throws -> [TrainingTemplate]
    /// `POST /trainingtemplate/add/` (контракт п. 3.2, 17).
    func create(_ input: TrainingTemplateInput) async throws -> TrainingTemplate
    /// `PUT /trainingtemplate/{id}/` — полная замена `name` и `details`; `id` только в URL,
    /// в `TrainingTemplateInSchema` его нет (контракт п. 3.2, 19).
    func update(id: Int, _ input: TrainingTemplateInput) async throws -> TrainingTemplate
    /// `DELETE /trainingtemplate/{id}/` — удалённый шаблон в ответе клиенту не нужен (контракт п. 3.2, 20).
    func delete(id: Int) async throws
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

    func create(_ input: TrainingTemplateInput) async throws -> TrainingTemplate {
        try await client.send(Self.createRequest(input))
    }

    func update(id: Int, _ input: TrainingTemplateInput) async throws -> TrainingTemplate {
        try await client.send(Self.updateRequest(id: id, input))
    }

    func delete(id: Int) async throws {
        _ = try await client.send(Self.deleteRequest(id: id))
    }

    static let listRequest = Request<[TrainingTemplateSummary]>(.get, "/user/trainingtemplates/")
    static let allRequest = Request<[TrainingTemplate]>(.get, "/trainingtemplate/all/")

    static func createRequest(_ input: TrainingTemplateInput) -> Request<TrainingTemplate> {
        Request(.post, "/trainingtemplate/add/", body: .json(input))
    }

    static func updateRequest(id: Int, _ input: TrainingTemplateInput) -> Request<TrainingTemplate> {
        Request(.put, "/trainingtemplate/\(id)/", body: .json(input))
    }

    static func deleteRequest(id: Int) -> Request<TrainingTemplate> {
        Request(.delete, "/trainingtemplate/\(id)/")
    }
}
