import Foundation

/// `RefreshTokenInSchema` — тело `POST /refresh/`.
nonisolated struct RefreshTokenInput: Codable, Sendable, Equatable {
    let refreshToken: String
}
