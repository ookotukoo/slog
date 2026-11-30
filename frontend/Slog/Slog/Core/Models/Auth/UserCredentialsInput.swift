import Foundation

/// `UserCredentialsInSchema` — тело `POST /signup/user_credentials/`.
nonisolated struct UserCredentialsInput: Codable, Sendable, Equatable {
    /// Email; в БД не длиннее 50 символов.
    let login: String
    let password: String
}
