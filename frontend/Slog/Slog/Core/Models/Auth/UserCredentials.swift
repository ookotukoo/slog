import Foundation

/// `UserCredentialsOutSchema` — ответ `POST /signup/user_credentials/`.
nonisolated struct UserCredentials: Codable, Sendable, Equatable {
    let login: String
    /// Naive datetime сервера (без таймзоны), трактуется в локальной таймзоне.
    let createdAt: Date

    init(login: String, createdAt: Date) {
        self.login = login
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case login, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        login = try container.decode(String.self, forKey: .login)
        createdAt = try JSONCoding.decodeDate(container, forKey: .createdAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(login, forKey: .login)
        try container.encode(JSONCoding.string(from: createdAt, format: .dateTime), forKey: .createdAt)
    }
}
