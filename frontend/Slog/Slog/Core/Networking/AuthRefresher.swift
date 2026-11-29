import Foundation
import os

/// Реализует `AuthSession` (Task 3): переводит приложение на экран логина.
@MainActor
protocol SignOutHandling: AnyObject, Sendable {
    func signOut()
}

/// Single-flight обновление access-токена: параллельные 401 ждут один `POST /refresh/`.
actor AuthRefresher {
    typealias RefreshCall = @Sendable (_ refreshToken: String) async throws -> AuthTokens

    private let tokenStorage: any TokenStoring
    private let refreshCall: RefreshCall
    private weak var signOutHandler: (any SignOutHandling)?
    private var inFlight: Task<String, Error>?

    init(
        tokenStorage: any TokenStoring,
        signOutHandler: (any SignOutHandling)? = nil,
        refreshCall: @escaping RefreshCall
    ) {
        self.tokenStorage = tokenStorage
        self.signOutHandler = signOutHandler
        self.refreshCall = refreshCall
    }

    func setSignOutHandler(_ handler: (any SignOutHandling)?) {
        signOutHandler = handler
    }

    /// - Parameter rejectedAccessToken: токен, на который сервер ответил 401.
    /// - Returns: актуальный access-токен для повтора запроса.
    func refreshIfNeeded(rejectedAccessToken: String?) async throws -> String {
        if let inFlight {
            return try await inFlight.value
        }
        // Задача ставится до первого await, иначе реентрантный вызов запустит второй refresh.
        let task = Task { try await self.refresh(rejectedAccessToken: rejectedAccessToken) }
        inFlight = task
        defer { inFlight = nil }
        return try await task.value
    }

    private func refresh(rejectedAccessToken: String?) async throws -> String {
        // Запрос мог получить 401 со старым токеном уже после завершения чужого refresh.
        if let current = await tokenStorage.accessToken(), current != rejectedAccessToken {
            return current
        }
        guard let refreshToken = await tokenStorage.refreshToken() else {
            await signOut()
            throw AppError.unauthorized
        }
        do {
            let tokens = try await refreshCall(refreshToken)
            try await tokenStorage.save(tokens)
            Logger.auth.info("Access token refreshed")
            return tokens.access
        } catch AppError.unauthorized, AppError.validation {
            await signOut()
            throw AppError.unauthorized
        } catch {
            // Сеть/сервер недоступны — сессию не обрываем, пользователь повторит позже.
            Logger.auth.error("Token refresh failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    private func signOut() async {
        Logger.auth.notice("Refresh failed, signing out")
        try? await tokenStorage.clear()
        await signOutHandler?.signOut()
    }
}
