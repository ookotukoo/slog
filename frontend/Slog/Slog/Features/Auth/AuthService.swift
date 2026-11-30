import Foundation

/// Ручки авторизации и профиля для `AuthSession`. Logout в API нет (контракт, п. 2.1) —
/// он чисто клиентский и живёт в `AuthSession.signOut()`.
nonisolated protocol AuthService: Sendable {
    /// `POST /signin/`. Неверная пара логин/пароль → `AuthFailure.invalidCredentials`.
    func login(credentials: UserCredentialsInput) async throws -> Token
    /// Шаг 1 регистрации: `POST /signup/user_credentials/`, затем вход теми же данными —
    /// ручка создания учётки токен не возвращает (контракт, п. 2.2).
    func signUpCredentials(login: String, password: String) async throws -> Token
    /// `POST /refresh/`.
    func refresh(refreshToken: String) async throws -> Token
    /// `GET /user/`. `AppError.notFound` — профиль ещё не создан.
    func loadProfile() async throws -> UserProfile
    /// Шаг 2 регистрации: `POST /signup/profile/`.
    func createProfile(_ profile: UserProfileInput) async throws -> UserProfile
}

nonisolated struct LiveAuthService: AuthService {
    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func login(credentials: UserCredentialsInput) async throws -> Token {
        let request = Request<Token>(
            .post, "/signin/",
            body: .form([
                URLQueryItem(name: "username", value: credentials.login),
                URLQueryItem(name: "password", value: credentials.password)
            ]),
            requiresAuth: false
        )
        do {
            return try await client.send(request)
        } catch AppError.unauthorized {
            throw AuthFailure.invalidCredentials
        }
    }

    func signUpCredentials(login: String, password: String) async throws -> Token {
        let credentials = UserCredentialsInput(login: login, password: password)
        let request = Request<UserCredentials>(
            .post, "/signup/user_credentials/",
            body: .json(credentials),
            requiresAuth: false
        )
        _ = try await client.send(request)
        return try await self.login(credentials: credentials)
    }

    func refresh(refreshToken: String) async throws -> Token {
        let request = Request<Token>(
            .post, "/refresh/",
            body: .json(RefreshTokenInput(refreshToken: refreshToken)),
            requiresAuth: false
        )
        return try await client.send(request)
    }

    func loadProfile() async throws -> UserProfile {
        try await client.send(Request<UserProfile>(.get, "/user/"))
    }

    func createProfile(_ profile: UserProfileInput) async throws -> UserProfile {
        try await client.send(Request<UserProfile>(.post, "/signup/profile/", body: .json(profile)))
    }
}
