import Foundation

nonisolated struct AuthTokens: Sendable, Equatable {
    let access: String
    let refresh: String
}

/// Абстракция нужна, чтобы APIClient и AuthRefresher тестировались без Keychain.
nonisolated protocol TokenStoring: Sendable {
    func accessToken() async -> String?
    func refreshToken() async -> String?
    func save(_ tokens: AuthTokens) async throws
    /// Логин (email) текущей сессии: нужен только для показа — из токена клиент его не достаёт.
    func login() async -> String?
    /// `nil` удаляет сохранённый логин.
    func saveLogin(_ login: String?) async throws
    /// Удаляет всю сессию: оба токена и логин.
    func clear() async throws
}

nonisolated struct TokenStorage: TokenStoring {
    private enum Key {
        static let access = "auth.accessToken"
        static let refresh = "auth.refreshToken"
        static let login = "auth.login"
    }

    private let keychain: KeychainStore

    init(keychain: KeychainStore = KeychainStore()) {
        self.keychain = keychain
    }

    // Ошибка чтения Keychain равносильна отсутствию токена: пользователь просто войдёт заново.
    func accessToken() async -> String? {
        try? await keychain.get(Key.access)
    }

    func refreshToken() async -> String? {
        try? await keychain.get(Key.refresh)
    }

    func save(_ tokens: AuthTokens) async throws {
        try await keychain.set(tokens.access, for: Key.access)
        try await keychain.set(tokens.refresh, for: Key.refresh)
    }

    func login() async -> String? {
        try? await keychain.get(Key.login)
    }

    func saveLogin(_ login: String?) async throws {
        if let login {
            try await keychain.set(login, for: Key.login)
        } else {
            try await keychain.delete(Key.login)
        }
    }

    func clear() async throws {
        try await keychain.delete(Key.access)
        try await keychain.delete(Key.refresh)
        try await keychain.delete(Key.login)
    }
}
