import Foundation
import Testing
@testable import Slog

// MARK: - AuthSession: запуск и вход

@MainActor
struct AuthSessionTests {

    @Test func startsUnauthenticatedWithoutTokens() async {
        let (session, _, _) = makeSession()

        #expect(session.state == .checking)
        await session.restoration?.value

        #expect(session.state == .unauthenticated)
        #expect(session.needsProfileSetup == false)
    }

    @Test func restoresSessionFromStoredAccessToken() async {
        let (session, _, _) = makeSession(tokens: AuthTestTokenStorage(access: "access", refresh: "refresh"))

        await session.restoration?.value

        #expect(session.state == .authenticated(.fixture))
        #expect(session.currentUser == .fixture)
    }

    @Test func restoreWithServerErrorKeepsTokensAndShowsLogin() async {
        let tokens = AuthTestTokenStorage(access: "access", refresh: "refresh")
        let (session, _, _) = makeSession(
            service: StubAuthService(loadProfileError: .server("")),
            tokens: tokens
        )

        await session.restoration?.value

        #expect(session.state == .unauthenticated)
        #expect(session.needsProfileSetup == false)
        #expect(session.lastError == .app(.server("")))
        #expect(await tokens.accessToken() == "access")
    }

    @Test func successfulSignInAuthenticatesAndStoresTokens() async {
        let (session, tokens, service) = makeSession()
        await session.restoration?.value

        await session.signIn(login: "user@example.com", password: "secret")

        #expect(session.state == .authenticated(.fixture))
        #expect(session.currentUser == .fixture)
        #expect(session.lastError == nil)
        #expect(await tokens.accessToken() == "access")
        #expect(await tokens.refreshToken() == "refresh")
        #expect(await service.loginCredentials == [UserCredentialsInput(login: "user@example.com", password: "secret")])
    }

    @Test func wrongPasswordLeavesUnauthenticatedWithError() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(loginError: .invalidCredentials))
        await session.restoration?.value

        await session.signIn(login: "user@example.com", password: "wrong")

        #expect(session.state == .unauthenticated)
        #expect(session.currentUser == nil)
        #expect(session.lastError == .invalidCredentials)
        #expect(session.lastError?.message == String(localized: "auth.login.error.invalid_credentials"))
        #expect(await tokens.accessToken() == nil)
    }

    @Test func signOutClearsTokensAndState() async {
        let tokens = AuthTestTokenStorage(access: "access", refresh: "refresh")
        let (session, _, _) = makeSession(tokens: tokens)
        await session.restoration?.value
        #expect(session.state == .authenticated(.fixture))

        await session.signOut()

        #expect(session.state == .unauthenticated)
        #expect(session.currentUser == nil)
        #expect(await tokens.accessToken() == nil)
        #expect(await tokens.refreshToken() == nil)
    }

    @Test func failedRefreshInAuthRefresherSignsSessionOut() async throws {
        let tokens = AuthTestTokenStorage(access: "expired-access", refresh: "expired-refresh")
        let (session, _, _) = makeSession(tokens: tokens)
        await session.restoration?.value
        #expect(session.state == .authenticated(.fixture))

        let refresher = AuthRefresher(tokenStorage: tokens, signOutHandler: session) { _ in
            throw AppError.unauthorized
        }
        await #expect(throws: AppError.unauthorized) {
            try await refresher.refreshIfNeeded(rejectedAccessToken: "expired-access")
        }

        #expect(session.state == .unauthenticated)
        #expect(session.currentUser == nil)
        #expect(await tokens.accessToken() == nil)
        #expect(await tokens.refreshToken() == nil)
    }
}

// MARK: - AuthSession: логин

@MainActor
struct AuthSessionLoginTests {

    @Test func signInStoresLogin() async {
        let (session, tokens, _) = makeSession()
        await session.restoration?.value
        #expect(session.login == "")

        await session.signIn(login: "user@example.com", password: "secret")

        #expect(session.login == "user@example.com")
        #expect(await tokens.login() == "user@example.com")
    }

    @Test func signUpCredentialsStoresLogin() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(loadProfileError: .notFound("")))
        await session.restoration?.value

        await session.signUpCredentials(login: "new@example.com", password: "secret")

        #expect(session.login == "new@example.com")
        #expect(await tokens.login() == "new@example.com")
    }

    @Test func signUpWithExistingEmailStoresLogin() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(signUpError: .server("Почта уже используется")))
        await session.restoration?.value

        await session.signUpCredentials(login: "user@example.com", password: "secret")

        #expect(session.state == .authenticated(.fixture))
        #expect(await tokens.login() == "user@example.com")
    }

    @Test func failedSignInDoesNotStoreLogin() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(loginError: .invalidCredentials))
        await session.restoration?.value

        await session.signIn(login: "user@example.com", password: "wrong")

        #expect(session.login == "")
        #expect(await tokens.login() == nil)
    }

    /// Логин сохранён до загрузки профиля; при её ошибке сессия не должна оставить его в Keychain.
    @Test func signInWithProfileErrorClearsLogin() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(loadProfileError: .server("")))
        await session.restoration?.value

        await session.signIn(login: "user@example.com", password: "secret")

        #expect(session.state == .unauthenticated)
        #expect(session.login == "")
        #expect(await tokens.login() == nil)
    }

    @Test func signOutClearsLogin() async {
        let tokens = AuthTestTokenStorage(access: "access", refresh: "refresh", login: "user@example.com")
        let (session, _, _) = makeSession(tokens: tokens)
        await session.restoration?.value
        #expect(session.login == "user@example.com")

        await session.signOut()

        #expect(session.login == "")
        #expect(await tokens.login() == nil)
        #expect(await tokens.accessToken() == nil)
    }

    @Test func failedRefreshClearsLogin() async throws {
        let tokens = AuthTestTokenStorage(access: "expired", refresh: "expired", login: "user@example.com")
        let (session, _, _) = makeSession(tokens: tokens)
        await session.restoration?.value
        let refresher = AuthRefresher(tokenStorage: tokens, signOutHandler: session) { _ in
            throw AppError.unauthorized
        }

        _ = try? await refresher.refreshIfNeeded(rejectedAccessToken: "expired")

        #expect(session.login == "")
        #expect(await tokens.login() == nil)
    }

    @Test func restoreReadsStoredLogin() async {
        let tokens = AuthTestTokenStorage(access: "access", refresh: "refresh", login: "user@example.com")
        let (session, _, _) = makeSession(tokens: tokens)

        await session.restoration?.value

        #expect(session.state == .authenticated(.fixture))
        #expect(session.login == "user@example.com")
    }

    /// Вход был до Task 7: токены есть, логина нет — не угадываем, сессию не рвём.
    @Test func restoreWithoutStoredLoginKeepsEmptyLogin() async {
        let tokens = AuthTestTokenStorage(access: "access", refresh: "refresh", login: nil)
        let (session, _, _) = makeSession(tokens: tokens)

        await session.restoration?.value

        #expect(session.state == .authenticated(.fixture))
        #expect(session.login == "")
        #expect(await tokens.login() == nil)
    }

    /// Логин без токенов — не сессия: не показываем его на экране входа.
    @Test func restoreWithoutTokensIgnoresStoredLogin() async {
        let tokens = AuthTestTokenStorage(access: nil, refresh: nil, login: "user@example.com")
        let (session, _, _) = makeSession(tokens: tokens)

        await session.restoration?.value

        #expect(session.state == .unauthenticated)
        #expect(session.login == "")
    }

    @Test func replaceCurrentUserUpdatesAuthenticatedState() async {
        let tokens = AuthTestTokenStorage(access: "access", refresh: "refresh")
        let (session, _, _) = makeSession(tokens: tokens)
        await session.restoration?.value
        let updated = UserProfile(
            id: 7, name: "Пётр", lastName: "Иванов", weight: 90, height: 185,
            birthDate: UserProfile.fixture.birthDate, gender: .male
        )

        session.replaceCurrentUser(updated)

        #expect(session.currentUser == updated)
        #expect(session.state == .authenticated(updated))
    }
}

// MARK: - TokenStorage (настоящий Keychain)

@Suite(.serialized)
struct TokenStorageKeychainTests {

    @Test func loginRoundTripAndClearedWithTokens() async throws {
        // Отдельный service, чтобы не задеть сессию приложения в симуляторе.
        let storage = TokenStorage(keychain: KeychainStore(service: "Slog.tests.\(UUID().uuidString)"))
        #expect(await storage.login() == nil)

        try await storage.save(AuthTokens(access: "a", refresh: "r"))
        try await storage.saveLogin("user@example.com")
        #expect(await storage.login() == "user@example.com")
        #expect(await storage.accessToken() == "a")

        try await storage.saveLogin("other@example.com")
        #expect(await storage.login() == "other@example.com")

        try await storage.saveLogin(nil)
        #expect(await storage.login() == nil)
        #expect(await storage.accessToken() == "a")

        try await storage.saveLogin("user@example.com")
        try await storage.clear()
        #expect(await storage.login() == nil)
        #expect(await storage.accessToken() == nil)
        #expect(await storage.refreshToken() == nil)
    }
}

// MARK: - AuthSession: онбординг

@MainActor
struct OnboardingTests {

    @Test func fullOnboardingCredentialsThenProfileAuthenticates() async {
        let (session, tokens, service) = makeSession(service: StubAuthService(loadProfileError: .notFound("")))
        await session.restoration?.value

        await session.signUpCredentials(login: "new@example.com", password: "secret")

        #expect(session.state == .unauthenticated)
        #expect(session.needsProfileSetup)
        #expect(session.lastError == nil)
        #expect(await tokens.accessToken() == "access")
        #expect(await service.signUpCredentials == [UserCredentialsInput(login: "new@example.com", password: "secret")])

        await session.completeProfile(.fixture)

        #expect(session.state == .authenticated(.fixture))
        #expect(session.needsProfileSetup == false)
        #expect(await service.createdProfiles == [.fixture])
    }

    /// Повторный запуск с прерванной регистрацией: start → `GET /user/` → 404.
    @Test func relaunchAfterInterruptedSignUpOpensProfileSetup() async {
        let tokens = AuthTestTokenStorage(access: nil, refresh: nil)
        let service = StubAuthService(loadProfileError: .notFound("Пользователя с ID 7 не существует."))
        let (firstLaunch, _, _) = makeSession(service: service, tokens: tokens)
        await firstLaunch.restoration?.value
        await firstLaunch.signUpCredentials(login: "new@example.com", password: "secret")

        let (relaunch, _, _) = makeSession(service: service, tokens: tokens)
        await relaunch.restoration?.value

        #expect(relaunch.state == .unauthenticated)
        #expect(relaunch.needsProfileSetup)
        #expect(relaunch.lastError == nil)
        #expect(await tokens.accessToken() == "access")
        #expect(RegisterRoute.initialPath(needsProfileSetup: relaunch.needsProfileSetup) == [.profile])
    }

    @Test func signInWithoutProfileOpensProfileSetupAndKeepsTokens() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(loadProfileError: .notFound("")))
        await session.restoration?.value

        await session.signIn(login: "user@example.com", password: "secret")

        #expect(session.state == .unauthenticated)
        #expect(session.needsProfileSetup)
        #expect(session.lastError == nil)
        #expect(await tokens.accessToken() == "access")
    }

    @Test func signUpWithExistingEmailResumesProfileSetup() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(
            signUpError: .server("Почта уже используется"),
            loadProfileError: .notFound("")
        ))
        await session.restoration?.value

        await session.signUpCredentials(login: "user@example.com", password: "secret")

        #expect(session.needsProfileSetup)
        #expect(session.lastError == nil)
        #expect(await tokens.accessToken() == "access")
    }

    @Test func existingEmailWithWrongPasswordShowsServerError() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(
            loginError: .invalidCredentials,
            signUpError: .server("Почта уже используется")
        ))
        await session.restoration?.value

        await session.signUpCredentials(login: "user@example.com", password: "other")

        #expect(session.needsProfileSetup == false)
        #expect(session.lastError == .app(.server("Почта уже используется")))
        #expect(await tokens.accessToken() == nil)
    }

    @Test func profileErrorKeepsProfileSetupWithError() async {
        let service = StubAuthService(loadProfileError: .notFound(""), createProfileError: .server(""))
        let (session, tokens, _) = makeSession(service: service)
        await session.restoration?.value
        await session.signUpCredentials(login: "new@example.com", password: "secret")
        let vm = ProfileSetupVM(session: session)
        fill(vm)

        await vm.submit()

        #expect(session.state == .unauthenticated)
        #expect(session.needsProfileSetup)
        #expect(vm.serverErrorMessage == "Ошибка сервера. Попробуйте позже.")
        #expect(vm.failureCount == 1)
        #expect(await tokens.accessToken() == "access")
        #expect(await service.createdProfiles == [.fixture])
    }

    @Test func cancelProfileSetupSignsOut() async {
        let (session, tokens, _) = makeSession(service: StubAuthService(loadProfileError: .notFound("")))
        await session.restoration?.value
        await session.signUpCredentials(login: "new@example.com", password: "secret")

        await session.cancelProfileSetup()

        #expect(session.state == .unauthenticated)
        #expect(session.needsProfileSetup == false)
        #expect(await tokens.accessToken() == nil)
    }

    @Test func initialPathStartsAtCredentialsForNewUser() {
        #expect(RegisterRoute.initialPath(needsProfileSetup: false).isEmpty)
    }
}

// MARK: - Валидация шагов

@MainActor
struct CredentialsStepValidationTests {

    @Test func credentialRules() {
        #expect(AuthValidator.Credentials.loginError("user@example.com") == nil)
        #expect(AuthValidator.Credentials.loginError("") != nil)
        #expect(AuthValidator.Credentials.loginError("not-an-email") != nil)
        #expect(AuthValidator.Credentials.loginError(String(repeating: "a", count: 40) + "@example.com") != nil)
        #expect(AuthValidator.Credentials.passwordError("") != nil)
        #expect(AuthValidator.Credentials.passwordError(String(repeating: "x", count: 255)) == nil)
        #expect(AuthValidator.Credentials.passwordError(String(repeating: "x", count: 256)) != nil)
        #expect(AuthValidator.Credentials.confirmationError(password: "a", confirmation: "a") == nil)
        #expect(AuthValidator.Credentials.confirmationError(password: "a", confirmation: "b") == String(localized: "auth.validation.confirmation.mismatch"))
        #expect(AuthValidator.Credentials.confirmationError(password: "a", confirmation: "") != nil)
    }

    @Test func invalidFormDoesNotCallServer() async {
        let (session, _, service) = makeSession()
        await session.restoration?.value
        let vm = CredentialsVM(session: session)
        vm.login = "user@example.com"
        vm.password = "secret"
        vm.confirmation = "secret1"
        #expect(vm.error(for: .confirmation) == nil)

        await vm.submit()

        #expect(vm.error(for: .confirmation) == String(localized: "auth.validation.confirmation.mismatch"))
        #expect(vm.error(for: .login) == nil)
        #expect(vm.failureCount == 1)
        #expect(await service.signUpCredentials.isEmpty)
        #expect(session.needsProfileSetup == false)
    }

    @Test func validFormTrimsLoginAndProceeds() async {
        let (session, _, service) = makeSession(service: StubAuthService(loadProfileError: .notFound("")))
        await session.restoration?.value
        let vm = CredentialsVM(session: session)
        vm.login = "  user@example.com "
        vm.password = "secret"
        vm.confirmation = "secret"

        await vm.submit()

        #expect(await service.signUpCredentials == [UserCredentialsInput(login: "user@example.com", password: "secret")])
        #expect(session.needsProfileSetup)
    }
}

@MainActor
struct ProfileStepValidationTests {

    @Test func profileBoundsAreExclusiveAsInContract() {
        #expect(AuthValidator.Profile.weightError("0") != nil)
        #expect(AuthValidator.Profile.weightError("1") == nil)
        #expect(AuthValidator.Profile.weightError("699") == nil)
        #expect(AuthValidator.Profile.weightError("700") != nil)
        #expect(AuthValidator.Profile.weightError("82.5") != nil)
        #expect(AuthValidator.Profile.heightError("30") != nil)
        #expect(AuthValidator.Profile.heightError("31") == nil)
        #expect(AuthValidator.Profile.heightError("299") == nil)
        #expect(AuthValidator.Profile.heightError("300") != nil)
    }

    @Test func profileTextAndEnumRules() {
        #expect(AuthValidator.Profile.nameError("  ") != nil)
        #expect(AuthValidator.Profile.nameError(String(repeating: "я", count: 50)) == nil)
        #expect(AuthValidator.Profile.nameError(String(repeating: "я", count: 51)) != nil)
        #expect(AuthValidator.Profile.lastNameError("") == nil)
        #expect(AuthValidator.Profile.lastNameError(String(repeating: "я", count: 71)) != nil)
        #expect(AuthValidator.Profile.genderError(.female) == nil)
        #expect(AuthValidator.Profile.genderError(.unknown("X")) != nil)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(AuthValidator.Profile.birthDateError(now.addingTimeInterval(86_400), now: now) != nil)
    }

    @Test func invalidProfileDoesNotCallServer() async {
        let (session, _, service) = makeSession()
        await session.restoration?.value
        let vm = ProfileSetupVM(session: session)
        fill(vm)
        vm.weight = "700"

        await vm.submit()

        #expect(vm.error(for: .weight) == String(localized: "auth.validation.weight.out_of_range", defaultValue: "\(1) \(699)"))
        #expect(vm.error(for: .name) == nil)
        #expect(vm.failureCount == 1)
        #expect(await service.createdProfiles.isEmpty)
    }

    @Test func makeProfileTrimsAndDropsEmptyLastName() async {
        let (session, _, _) = makeSession()
        let vm = ProfileSetupVM(session: session)
        fill(vm)
        vm.name = " Алексей "
        vm.lastName = "   "
        vm.weight = " 82 "

        #expect(vm.makeProfile() == .fixture)
    }
}

// MARK: - LiveAuthService

@Suite(.serialized)
struct LiveAuthServiceTests {

    private static let tokenJSON = """
    {"access_token": "new-access", "refresh_token": "new-refresh", "token_type": "bearer"}
    """

    @Test func loginSendsFormAndDecodesToken() async throws {
        AuthStubURLProtocol.setHandler { request in
            #expect(request.url?.path() == "/signin/")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
            let body = AuthStubURLProtocol.body(of: request).map { String(decoding: $0, as: UTF8.self) }
            #expect(body == "username=user%40example.com&password=secret")
            return (200, Self.tokenJSON)
        }

        let token = try await makeService().login(
            credentials: UserCredentialsInput(login: "user@example.com", password: "secret")
        )

        #expect(token == Token(accessToken: "new-access", refreshToken: "new-refresh", tokenType: "bearer"))
    }

    @Test func login401MapsToInvalidCredentials() async {
        AuthStubURLProtocol.setHandler { _ in (401, #"{"detail": "Incorrect username or password"}"#) }

        await #expect(throws: AuthFailure.invalidCredentials) {
            try await makeService().login(credentials: UserCredentialsInput(login: "a@b.cd", password: "x"))
        }
    }

    @Test func signUpCredentialsCreatesAccountThenSignsIn() async throws {
        let paths = PathRecorder()
        AuthStubURLProtocol.setHandler { request in
            let path = request.url?.path() ?? ""
            paths.append(path)
            if path == "/signup/user_credentials/" {
                return (200, #"{"login": "a@b.cd", "created_at": "2025-01-31T12:34:56.123456"}"#)
            }
            return (200, Self.tokenJSON)
        }

        let token = try await makeService().signUpCredentials(login: "a@b.cd", password: "x")

        #expect(token.accessToken == "new-access")
        #expect(paths.values == ["/signup/user_credentials/", "/signin/"])
    }

    @Test func createProfileSendsBearerAndContractBody() async throws {
        AuthStubURLProtocol.setHandler { request in
            #expect(request.url?.path() == "/signup/profile/")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer stored-access")
            let body = AuthStubURLProtocol.body(of: request)
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            #expect(body?["age"] as? String == "1995-04-12")
            #expect(body?["gender"] as? String == "M")
            #expect(body?["weight"] as? Int == 82)
            #expect(body?.keys.contains("last_name") == true)
            return (200, """
            {"id": 7, "name": "Алексей", "last_name": null, "weight": 82, "height": 180,
             "age": "1995-04-12", "gender": "M"}
            """)
        }

        let user = try await makeService(access: "stored-access").createProfile(.fixture)

        #expect(user == .fixture)
    }

    private func makeService(access: String? = nil) -> LiveAuthService {
        LiveAuthService(client: APIClient(
            config: AppConfig(baseURL: URL(string: "http://test.local:8000")!),
            session: AuthStubURLProtocol.makeSession(),
            tokenStorage: AuthTestTokenStorage(access: access, refresh: nil)
        ))
    }
}

// MARK: - Helpers

// Дефолтные аргументы вычисляются вне MainActor, поэтому заглушки создаём внутри.
@MainActor
private func makeSession(
    service: StubAuthService? = nil,
    tokens: AuthTestTokenStorage? = nil
) -> (AuthSession, AuthTestTokenStorage, StubAuthService) {
    let service = service ?? StubAuthService()
    let tokens = tokens ?? AuthTestTokenStorage(access: nil, refresh: nil)
    return (AuthSession(service: service, tokenStorage: tokens), tokens, service)
}

@MainActor
private func fill(_ vm: ProfileSetupVM) {
    vm.name = "Алексей"
    vm.lastName = ""
    vm.weight = "82"
    vm.height = "180"
    vm.birthDate = UserProfile.fixture.birthDate
    vm.gender = .male
}

// MARK: - Test doubles

private extension UserProfile {
    static let fixture = UserProfile(
        id: 7, name: "Алексей", lastName: nil, weight: 82, height: 180,
        birthDate: DateComponents(calendar: Calendar(identifier: .gregorian), year: 1995, month: 4, day: 12).date!,
        gender: .male
    )
}

private extension UserProfileInput {
    static let fixture = UserProfileInput(
        name: "Алексей", lastName: nil, weight: 82, height: 180,
        birthDate: UserProfile.fixture.birthDate, gender: .male
    )
}

/// Имитирует сервер: `loadProfileError == .notFound` — учётка без профиля; `createProfile` профиль создаёт.
private actor StubAuthService: AuthService {
    private let loginError: AuthFailure?
    private let signUpError: AppError?
    private var loadProfileError: AppError?
    private let createProfileError: AppError?
    private(set) var loginCredentials: [UserCredentialsInput] = []
    private(set) var signUpCredentials: [UserCredentialsInput] = []
    private(set) var createdProfiles: [UserProfileInput] = []

    private let token = Token(accessToken: "access", refreshToken: "refresh", tokenType: "bearer")

    init(
        loginError: AuthFailure? = nil,
        signUpError: AppError? = nil,
        loadProfileError: AppError? = nil,
        createProfileError: AppError? = nil
    ) {
        self.loginError = loginError
        self.signUpError = signUpError
        self.loadProfileError = loadProfileError
        self.createProfileError = createProfileError
    }

    func login(credentials: UserCredentialsInput) async throws -> Token {
        loginCredentials.append(credentials)
        if let loginError { throw loginError }
        return token
    }

    func signUpCredentials(login: String, password: String) async throws -> Token {
        signUpCredentials.append(UserCredentialsInput(login: login, password: password))
        if let signUpError { throw signUpError }
        return token
    }

    func refresh(refreshToken: String) async throws -> Token {
        token
    }

    func loadProfile() async throws -> UserProfile {
        if let loadProfileError { throw loadProfileError }
        return .fixture
    }

    func createProfile(_ profile: UserProfileInput) async throws -> UserProfile {
        createdProfiles.append(profile)
        if let createProfileError { throw createProfileError }
        loadProfileError = nil
        return .fixture
    }
}

private actor AuthTestTokenStorage: TokenStoring {
    private var access: String?
    private var refresh: String?
    private var storedLogin: String?

    init(access: String?, refresh: String?, login: String? = nil) {
        self.access = access
        self.refresh = refresh
        self.storedLogin = login
    }

    func login() -> String? { storedLogin }
    func saveLogin(_ login: String?) { storedLogin = login }

    func accessToken() -> String? { access }
    func refreshToken() -> String? { refresh }

    func save(_ tokens: AuthTokens) {
        access = tokens.access
        refresh = tokens.refresh
    }

    func clear() {
        access = nil
        refresh = nil
        storedLogin = nil
    }
}

private final class PathRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    var values: [String] { lock.withLock { storage } }

    func append(_ value: String) {
        lock.withLock { storage.append(value) }
    }
}

private final class AuthStubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (Int, String)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?

    static func setHandler(_ newHandler: @escaping Handler) {
        lock.withLock { handler = newHandler }
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthStubURLProtocol.self]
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
        let (status, body) = handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

