import Foundation

/// `Token` — ответ `POST /signin/` и `POST /refresh/`.
nonisolated struct Token: Codable, Sendable, Equatable {
    let accessToken: String
    let refreshToken: String
    /// Всегда `"bearer"`; в контракте это строка, а не enum.
    let tokenType: String
}
