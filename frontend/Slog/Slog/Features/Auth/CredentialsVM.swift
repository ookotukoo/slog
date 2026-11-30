import Foundation
import Observation

/// Шаг 1 онбординга: создание учётки.
@Observable
@MainActor
final class CredentialsVM {
    enum Field: Hashable, CaseIterable {
        case login, password, confirmation
    }

    var login = ""
    var password = ""
    var confirmation = ""
    var isPasswordVisible = false
    /// Ошибки полей показываем только после первой попытки отправки, чтобы не ругаться на пустую форму.
    private(set) var isValidationVisible = false
    private(set) var failureCount = 0

    let session: AuthSession

    init(session: AuthSession) {
        self.session = session
    }

    var isLoading: Bool { session.isLoading }

    var serverErrorMessage: String? { session.lastError?.message }

    var isValid: Bool {
        Field.allCases.allSatisfy { validationError(for: $0) == nil }
    }

    func error(for field: Field) -> String? {
        guard isValidationVisible else { return nil }
        return validationError(for: field)
    }

    func submit() async {
        guard !isLoading else { return }
        isValidationVisible = true
        session.clearError()
        guard isValid else {
            failureCount += 1
            return
        }
        await session.signUpCredentials(
            login: login.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password
        )
        if session.lastError != nil {
            failureCount += 1
        }
    }

    func clearServerError() {
        session.clearError()
    }

    private func validationError(for field: Field) -> String? {
        switch field {
        case .login: AuthValidator.Credentials.loginError(login)
        case .password: AuthValidator.Credentials.passwordError(password)
        case .confirmation: AuthValidator.Credentials.confirmationError(password: password, confirmation: confirmation)
        }
    }
}
