import Foundation
import Testing
@testable import Slog

// Обработчик URLProtocol глобальный, поэтому тесты сьюта не должны идти параллельно друг с другом.
@Suite(.serialized)
struct APIClientTests {

    private struct ProfileFixture: Decodable, Sendable, Equatable {
        let id: Int
        let name: String
        let lastName: String?
        let weight: Int
        let height: Int
        let age: Date
        let gender: String
    }

    private static let profileJSON = """
    {"id": 7, "name": "Алексей", "last_name": null, "weight": 82, "height": 180,
     "age": "1995-04-12", "gender": "M"}
    """

    private static let tokenJSON = """
    {"access_token": "new-access", "refresh_token": "new-refresh", "token_type": "bearer"}
    """

    private let profileRequest = Request<ProfileFixture>(.get, "/user/")

    private func makeClient(
        tokens: InMemoryTokenStorage,
        signOut: SignOutSpy? = nil
    ) -> APIClient {
        APIClient(
            config: AppConfig(baseURL: URL(string: "http://test.local:8000")!),
            session: StubURLProtocol.makeSession(),
            tokenStorage: tokens,
            signOutHandler: signOut
        )
    }

    // MARK: - Успешный GET

    @Test func getDecodesFixtureIntoModel() async throws {
        let tokens = InMemoryTokenStorage(access: "valid-access", refresh: "refresh")
        let recorder = RequestRecorder()
        StubURLProtocol.setHandler { request in
            recorder.append(request)
            return .json(200, Self.profileJSON)
        }

        let profile = try await makeClient(tokens: tokens).send(profileRequest)

        let birthday = DateComponents(calendar: Calendar(identifier: .gregorian), year: 1995, month: 4, day: 12).date!
        #expect(profile == ProfileFixture(
            id: 7, name: "Алексей", lastName: nil, weight: 82, height: 180, age: birthday, gender: "M"
        ))
        let request = try #require(recorder.requests.first)
        #expect(request.url?.absoluteString == "http://test.local:8000/user/")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer valid-access")
    }

    // MARK: - Refresh на 401

    @Test func parallel401TriggerSingleRefresh() async throws {
        let tokens = InMemoryTokenStorage(access: "expired-access", refresh: "old-refresh")
        let recorder = RequestRecorder()
        StubURLProtocol.setHandler { request in
            recorder.append(request)
            if request.url?.path() == "/refresh/" {
                // Держим refresh «в полёте», чтобы остальные 401 успели прийти, пока он не завершён.
                Thread.sleep(forTimeInterval: 0.2)
                return .json(200, Self.tokenJSON)
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer new-access" {
                return .json(200, Self.profileJSON)
            }
            return .json(401, #"{"detail": "Could not validate credentials"}"#)
        }
        let client = makeClient(tokens: tokens)
        let parallelRequests = 10

        let results = try await withThrowingTaskGroup(of: ProfileFixture.self) { group in
            for _ in 0..<parallelRequests {
                group.addTask { try await client.send(profileRequest) }
            }
            return try await group.reduce(into: [ProfileFixture]()) { $0.append($1) }
        }

        #expect(results.count == parallelRequests)
        let refreshRequests = recorder.requests.filter { $0.url?.path() == "/refresh/" }
        #expect(refreshRequests.count == 1)
        let refreshBody = try #require(refreshRequests.first.flatMap(StubURLProtocol.body(of:)))
        let sentJSON = try JSONSerialization.jsonObject(with: refreshBody) as? [String: String]
        #expect(sentJSON == ["refresh_token": "old-refresh"])
        #expect(refreshRequests.first?.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(await tokens.accessToken() == "new-access")
        #expect(await tokens.refreshToken() == "new-refresh")
    }

    @Test @MainActor func failedRefreshSignsOutAndClearsTokens() async throws {
        let tokens = InMemoryTokenStorage(access: "expired-access", refresh: "expired-refresh")
        let signOut = SignOutSpy()
        let recorder = RequestRecorder()
        StubURLProtocol.setHandler { request in
            recorder.append(request)
            if request.url?.path() == "/refresh/" {
                return .json(401, #"{"detail": "Invalid refresh token"}"#)
            }
            return .json(401, #"{"detail": "Could not validate credentials"}"#)
        }

        await #expect(throws: AppError.unauthorized) {
            try await makeClient(tokens: tokens, signOut: signOut).send(profileRequest)
        }

        #expect(signOut.callCount == 1)
        #expect(await tokens.accessToken() == nil)
        #expect(await tokens.refreshToken() == nil)
        // Исходный запрос + один refresh, без повтора после провала.
        #expect(recorder.requests.count == 2)
    }

    @Test func retriesRequestOnlyOnceAfterRefresh() async throws {
        let tokens = InMemoryTokenStorage(access: "expired-access", refresh: "refresh")
        let recorder = RequestRecorder()
        StubURLProtocol.setHandler { request in
            recorder.append(request)
            if request.url?.path() == "/refresh/" {
                return .json(200, Self.tokenJSON)
            }
            return .json(401, #"{"detail": "Could not validate credentials"}"#)
        }

        await #expect(throws: AppError.unauthorized) {
            try await makeClient(tokens: tokens).send(profileRequest)
        }
        let paths = recorder.requests.compactMap { $0.url?.path() }
        #expect(paths == ["/user/", "/refresh/", "/user/"])
    }

    // MARK: - Маппинг ошибок

    struct ErrorCase: Sendable, CustomTestStringConvertible {
        let status: Int
        let body: String
        let expected: AppError
        var testDescription: String { "\(status) → \(expected)" }
    }

    @Test(arguments: [
        ErrorCase(status: 400, body: #"{"detail": "Почта уже используется"}"#,
                  expected: .server("Почта уже используется")),
        ErrorCase(status: 403, body: #"{"detail": "У Вас недостаточно прав для выполнения данного действия"}"#,
                  expected: .server("У Вас недостаточно прав для выполнения данного действия")),
        ErrorCase(status: 404, body: #"{"detail": "Отсутствует список упражнений"}"#,
                  expected: .notFound("Отсутствует список упражнений")),
        ErrorCase(status: 422, body: #"{"detail": "Указанного типа упражнения нет."}"#,
                  expected: .validation("Указанного типа упражнения нет.")),
        ErrorCase(status: 422, body: """
                  {"detail": [{"loc": ["body", "time"], "msg": "Input should be greater than 0",
                  "type": "greater_than", "input": 0, "ctx": {"gt": 0}},
                  {"loc": ["body", "training_details", 0, "sets"], "msg": "Field required", "type": "missing"}]}
                  """,
                  expected: .validation("Input should be greater than 0\nField required")),
        ErrorCase(status: 500, body: "Internal Server Error", expected: .server("")),
        ErrorCase(status: 418, body: "", expected: .unknown),
        ErrorCase(status: 200, body: #"{"id": "not-a-number"}"#, expected: .decoding)
    ])
    func mapsHTTPResponsesToAppError(_ errorCase: ErrorCase) async throws {
        let tokens = InMemoryTokenStorage(access: "valid-access", refresh: "refresh")
        StubURLProtocol.setHandler { _ in .json(errorCase.status, errorCase.body) }

        await #expect(throws: errorCase.expected) {
            try await makeClient(tokens: tokens).send(profileRequest)
        }
    }

    @Test func mapsTransportFailureToNetworkError() async throws {
        let tokens = InMemoryTokenStorage(access: "valid-access", refresh: "refresh")
        StubURLProtocol.setHandler { _ in .failure(URLError(.notConnectedToInternet)) }

        await #expect(throws: AppError.network) {
            try await makeClient(tokens: tokens).send(profileRequest)
        }
    }

    @Test func serverMessageIsShownAndDefaultIsRussian() {
        #expect(AppError.server("").message == "Ошибка сервера. Попробуйте позже.")
        #expect(AppError.validation("Field required").message == "Field required")
    }

    // MARK: - Тела запросов

    @Test func formBodyPercentEncodesReservedCharacters() async throws {
        let tokens = InMemoryTokenStorage(access: nil, refresh: nil)
        let recorder = RequestRecorder()
        StubURLProtocol.setHandler { request in
            recorder.append(request)
            return .json(200, Self.tokenJSON)
        }
        let signIn = Request<EmptyResponse>(
            .post, "/signin/",
            body: .form([
                URLQueryItem(name: "username", value: "user+1@example.com"),
                URLQueryItem(name: "password", value: "p&ss=w rd")
            ]),
            requiresAuth: false
        )

        _ = try await makeClient(tokens: tokens).send(signIn)

        let request = try #require(recorder.requests.first)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        let body = try #require(StubURLProtocol.body(of: request))
        #expect(String(decoding: body, as: UTF8.self)
                == "username=user%2B1%40example.com&password=p%26ss%3Dw%20rd")
    }

    @Test func jsonEncoderKeepsSRPEAndSnakeCasesOtherKeys() throws {
        struct Payload: Encodable {
            let sRPE: Int
            let trainingDetails: [Int]
            let date: Date
        }
        let date = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2025, month: 1, day: 31).date!
        let data = try JSONCoding.makeEncoder().encode(Payload(sRPE: 7, trainingDetails: [1], date: date))
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["sRPE"] as? Int == 7)
        #expect(json["training_details"] as? [Int] == [1])
        #expect(json["date"] as? String == "2025-01-31")
    }

    @Test(arguments: [
        "2025-01-31T12:34:56.123456",
        "2025-01-31T12:34:56",
        "2025-01-31T12:34:56Z",
        "2025-01-31T12:34:56.123+03:00",
        "2025-01-31"
    ])
    func decoderParsesSupportedDateFormats(_ raw: String) {
        #expect(JSONCoding.parseDate(raw) != nil)
    }
}

// MARK: - Test doubles

private struct EmptyResponse: Decodable, Sendable {}

private actor InMemoryTokenStorage: TokenStoring {
    private var access: String?
    private var refresh: String?
    private var storedLogin: String?

    init(access: String?, refresh: String?) {
        self.access = access
        self.refresh = refresh
    }

    func accessToken() -> String? { access }
    func refreshToken() -> String? { refresh }

    func save(_ tokens: AuthTokens) {
        access = tokens.access
        refresh = tokens.refresh
    }

    func login() -> String? { storedLogin }
    func saveLogin(_ login: String?) { storedLogin = login }

    func clear() {
        access = nil
        refresh = nil
        storedLogin = nil
    }
}

@MainActor
private final class SignOutSpy: SignOutHandling {
    private(set) var callCount = 0

    func signOut() {
        callCount += 1
    }
}

private final class RequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [URLRequest] = []

    var requests: [URLRequest] {
        lock.withLock { storage }
    }

    func append(_ request: URLRequest) {
        lock.withLock { storage.append(request) }
    }
}

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    enum StubResponse {
        case json(Int, String)
        case failure(URLError)
    }

    typealias Handler = @Sendable (URLRequest) -> StubResponse

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?

    static func setHandler(_ newHandler: @escaping Handler) {
        lock.withLock { handler = newHandler }
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    /// URLSession передаёт тело в URLProtocol как поток, а не как `httpBody`.
    static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.lock.withLock({ Self.handler }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        switch handler(request) {
        case .json(let status, let body):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
