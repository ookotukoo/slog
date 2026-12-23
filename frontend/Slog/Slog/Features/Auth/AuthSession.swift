import Foundation
import Observation
import os

/// Состояние авторизации приложения; `SlogApp` роутит по `state`.
@Observable
@MainActor
final class AuthSession {
    enum State: Equatable {
        case checking
        case authenticated(UserProfile)
        case unauthenticated
    }

    var state: State = .checking
    private(set) var currentUser: UserProfile?
    /// Email текущей учётки для показа. Пустой, если неизвестен: вход был до того,
    /// как логин начали сохранять, — API его не отдаёт, появится после следующего входа.
    private(set) var login = ""
    private(set) var isLoading = false
    /// Ошибка последней операции для показа на экранах входа/регистрации.
    private(set) var lastError: AuthFailure?
    /// Токены есть, а `GET /user/` ответил 404: учётка создана без профиля.
    /// Не персистится — при каждом запуске заново выводится из `GET /user/`.
    private(set) var needsProfileSetup = false

    /// Восстановление сессии, запущенное в `init`; тесты дожидаются его через `value`.
    @ObservationIgnored private(set) var restoration: Task<Void, Never>?

    /// Единый клиент приложения: фичи получают его через `@Environment(\.apiClient)`,
    /// чтобы провал refresh разлогинивал именно эту сессию.
    let apiClient: APIClient?

    @ObservationIgnored private let service: any AuthService
    @ObservationIgnored private let tokenStorage: any TokenStoring
    @ObservationIgnored private let draftStorage: any DraftStoring

    /// - Parameter apiClient: клиент, чей `AuthRefresher` должен разлогинить сессию при провале refresh.
    init(
        service: any AuthService,
        tokenStorage: any TokenStoring,
        apiClient: APIClient? = nil,
        draftStorage: any DraftStoring = DraftStorage.shared
    ) {
        self.service = service
        self.tokenStorage = tokenStorage
        self.draftStorage = draftStorage
        self.apiClient = apiClient
        restoration = Task { [weak self] in
            if let apiClient, let self {
                await apiClient.setSignOutHandler(self)
            }
            await self?.restore()
        }
    }

    static func live() -> AuthSession {
        let tokenStorage = TokenStorage()
        let client = APIClient(tokenStorage: tokenStorage)
        return AuthSession(
            service: LiveAuthService(client: client),
            tokenStorage: tokenStorage,
            apiClient: client
        )
    }

    func clearError() {
        lastError = nil
    }

    func signIn(login: String, password: String) async {
        await perform(clearsTokensOnFailure: true) {
            let token = try await self.service.login(
                credentials: UserCredentialsInput(login: login, password: password)
            )
            try await self.save(token)
            await self.saveLogin(login)
            try await self.resolveProfile()
        }
    }

    /// Шаг 1 онбординга. Успех — `needsProfileSetup = true`, дальше `completeProfile`.
    func signUpCredentials(login: String, password: String) async {
        await perform(clearsTokensOnFailure: true) {
            do {
                let token = try await self.service.signUpCredentials(login: login, password: password)
                try await self.save(token)
                await self.saveLogin(login)
                self.needsProfileSetup = true
            } catch let registerError as AppError {
                // 400 «почта уже используется» может означать прерванную регистрацию этого же
                // пользователя: если пароль подходит — продолжаем как обычный вход.
                guard case .server = registerError,
                      let token = try? await self.service.login(
                          credentials: UserCredentialsInput(login: login, password: password)
                      ) else {
                    throw registerError
                }
                try await self.save(token)
                await self.saveLogin(login)
                try await self.resolveProfile()
            }
        }
    }

    /// Шаг 2 онбординга. При ошибке токены остаются — пользователь повторит с того же экрана.
    func completeProfile(_ profile: UserProfileInput) async {
        await perform(clearsTokensOnFailure: false) {
            let user = try await self.service.createProfile(profile)
            self.needsProfileSetup = false
            self.authenticate(user)
        }
    }

    /// Профиль изменён через `PUT /user/` — обновляем шапку в настройках без повторного запроса.
    func replaceCurrentUser(_ user: UserProfile) {
        guard case .authenticated = state else { return }
        authenticate(user)
    }

    /// Выход из незаконченного онбординга: учётка остаётся, профиль дозаполняется
    /// после следующего входа.
    func cancelProfileSetup() async {
        await signOut()
    }

    func signOut() async {
        do {
            // clear() удаляет и токены, и логин.
            try await tokenStorage.clear()
        } catch {
            Logger.auth.error("Token clear failed: \(error.localizedDescription, privacy: .public)")
        }
        // Только явный выход: при провале refresh черновик остаётся — его предложат после входа.
        do {
            try await draftStorage.delete()
        } catch {
            Logger.storage.error("Draft delete failed: \(error.localizedDescription, privacy: .public)")
        }
        resetToUnauthenticated()
    }

    private func restore() async {
        guard await tokenStorage.accessToken() != nil else {
            finishRestore()
            return
        }
        let storedLogin = await tokenStorage.login() ?? ""
        do {
            let user = try await service.loadProfile()
            finishRestore {
                self.login = storedLogin
                self.authenticate(user)
            }
        } catch AppError.notFound {
            finishRestore {
                self.login = storedLogin
                self.needsProfileSetup = true
            }
        } catch {
            // Токены не трогаем: сеть/сервер могли быть недоступны временно.
            Logger.auth.notice("Session restore failed: \(error.localizedDescription, privacy: .public)")
            finishRestore {
                self.login = storedLogin
                self.lastError = AuthFailure(error)
            }
        }
    }

    private func finishRestore(_ apply: () -> Void = {}) {
        // Пользователь мог успеть войти (или AuthRefresher — разлогинить), пока шло
        // восстановление, — не перетираем его результат.
        guard state == .checking else { return }
        state = .unauthenticated
        apply()
    }

    /// После получения токена: профиль есть — входим, 404 — дозаполняем профиль (п. 2.2).
    private func resolveProfile() async throws {
        do {
            authenticate(try await service.loadProfile())
        } catch AppError.notFound {
            needsProfileSetup = true
        }
    }

    private func perform(clearsTokensOnFailure: Bool, _ operation: () async throws -> Void) async {
        guard !isLoading else { return }
        isLoading = true
        lastError = nil
        defer { isLoading = false }
        do {
            try await operation()
        } catch is CancellationError {
            return
        } catch {
            if clearsTokensOnFailure {
                // Токены могли сохраниться до ошибки на загрузке профиля — не оставляем полусессию.
                try? await tokenStorage.clear()
                login = ""
            }
            lastError = AuthFailure(error)
        }
    }

    private func save(_ token: Token) async throws {
        do {
            try await tokenStorage.save(AuthTokens(access: token.accessToken, refresh: token.refreshToken))
        } catch {
            Logger.auth.error("Token save failed: \(error.localizedDescription, privacy: .public)")
            throw AppError.unknown
        }
    }

    private func saveLogin(_ newLogin: String) async {
        login = newLogin
        do {
            try await tokenStorage.saveLogin(newLogin)
        } catch {
            // Логин нужен только для показа: из-за него не срываем уже успешный вход.
            // В этом запуске он виден, после перезапуска — пустой до следующего входа.
            Logger.auth.error("Login save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func authenticate(_ user: UserProfile) {
        currentUser = user
        state = .authenticated(user)
    }

    private func resetToUnauthenticated() {
        currentUser = nil
        login = ""
        lastError = nil
        needsProfileSetup = false
        state = .unauthenticated
    }
}

extension AuthSession: SignOutHandling {
    /// Вызывается `AuthRefresher` при провале refresh: токены он уже удалил сам.
    func signOut() {
        resetToUnauthenticated()
    }
}
