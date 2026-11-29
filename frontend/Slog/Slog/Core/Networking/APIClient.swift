import Foundation

/// Единственная точка HTTP. Подставляет Bearer, на 401 обновляет токен и повторяет запрос один раз.
actor APIClient {
    private let transport: HTTPTransport
    private let tokenStorage: any TokenStoring
    private let refresher: AuthRefresher

    init(
        config: AppConfig = .current,
        session: URLSession = .shared,
        tokenStorage: any TokenStoring = TokenStorage(),
        signOutHandler: (any SignOutHandling)? = nil
    ) {
        let transport = HTTPTransport(baseURL: config.baseURL, session: session)
        self.transport = transport
        self.tokenStorage = tokenStorage
        self.refresher = AuthRefresher(tokenStorage: tokenStorage, signOutHandler: signOutHandler) { refreshToken in
            let token = try await transport.send(RefreshEndpoint(refreshToken: refreshToken), accessToken: nil)
            return AuthTokens(access: token.accessToken, refresh: token.refreshToken)
        }
    }

    func setSignOutHandler(_ handler: (any SignOutHandling)?) async {
        await refresher.setSignOutHandler(handler)
    }

    func send<E: Endpoint>(_ endpoint: E) async throws -> E.Response {
        guard endpoint.requiresAuth else {
            return try await transport.send(endpoint, accessToken: nil)
        }
        let accessToken = await tokenStorage.accessToken()
        do {
            return try await transport.send(endpoint, accessToken: accessToken)
        } catch AppError.unauthorized {
            let freshToken = try await refresher.refreshIfNeeded(rejectedAccessToken: accessToken)
            return try await transport.send(endpoint, accessToken: freshToken)
        }
    }
}

/// `POST /refresh/` (контракт, п. 2.3). Полноценная модель `Token` появится в Task 2.
private nonisolated struct RefreshEndpoint: Endpoint {
    struct Body: Encodable, Sendable {
        let refreshToken: String
    }

    struct Response: Decodable, Sendable {
        let accessToken: String
        let refreshToken: String
    }

    let refreshToken: String

    var method: HTTPMethod { .post }
    var path: String { "/refresh/" }
    var body: RequestBody? { .json(Body(refreshToken: refreshToken)) }
    var requiresAuth: Bool { false }
}
