import Foundation
import Observation

@Observable
@MainActor
final class LoginVM {
    var login = ""
    var password = ""
    var isPasswordVisible = false
    /// Триггер `sensoryFeedback`. Успех озвучивает `SlogApp`: экран входа к тому моменту уже скрыт.
    private(set) var failureCount = 0

    let session: AuthSession

    init(session: AuthSession) {
        self.session = session
    }

    var isLoading: Bool { session.isLoading }

    var canSubmit: Bool {
        !login.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty && !isLoading
    }

    var errorMessage: String? { session.lastError?.message }

    func submit() async {
        guard canSubmit else { return }
        await session.signIn(login: login.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
        if session.lastError != nil {
            failureCount += 1
        }
    }

    func clearError() {
        session.clearError()
    }
}
