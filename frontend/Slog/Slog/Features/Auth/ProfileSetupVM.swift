import Foundation
import Observation

/// Шаг 2 онбординга: создание профиля для уже аутентифицированной учётки.
@Observable
@MainActor
final class ProfileSetupVM {
    enum Field: Hashable, CaseIterable {
        case name, lastName, weight, height, birthDate, gender
    }

    var name = ""
    var lastName = ""
    var weight = ""
    var height = ""
    var birthDate: Date
    var gender: Gender = .male
    private(set) var isValidationVisible = false
    private(set) var failureCount = 0

    let session: AuthSession
    private let now: Date

    init(session: AuthSession, now: Date = .now) {
        self.session = session
        self.now = now
        birthDate = Calendar.current.date(byAdding: .year, value: -25, to: now) ?? now
    }

    var isLoading: Bool { session.isLoading }

    var serverErrorMessage: String? { session.lastError?.message }

    func error(for field: Field) -> String? {
        guard isValidationVisible else { return nil }
        return validationError(for: field)
    }

    func submit() async {
        guard !isLoading else { return }
        isValidationVisible = true
        session.clearError()
        guard let profile = makeProfile() else {
            failureCount += 1
            return
        }
        await session.completeProfile(profile)
        if session.lastError != nil {
            failureCount += 1
        }
    }

    func cancel() async {
        await session.cancelProfileSetup()
    }

    func clearServerError() {
        session.clearError()
    }

    /// `nil`, если хоть одно поле не прошло валидацию.
    func makeProfile() -> UserProfileInput? {
        guard Field.allCases.allSatisfy({ validationError(for: $0) == nil }),
              let weightValue = AuthValidator.Profile.parseInt(weight),
              let heightValue = AuthValidator.Profile.parseInt(height) else {
            return nil
        }
        let lastNameValue = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        return UserProfileInput(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            lastName: lastNameValue.isEmpty ? nil : lastNameValue,
            weight: weightValue,
            height: heightValue,
            birthDate: birthDate,
            gender: gender
        )
    }

    private func validationError(for field: Field) -> String? {
        switch field {
        case .name: AuthValidator.Profile.nameError(name)
        case .lastName: AuthValidator.Profile.lastNameError(lastName)
        case .weight: AuthValidator.Profile.weightError(weight)
        case .height: AuthValidator.Profile.heightError(height)
        case .birthDate: AuthValidator.Profile.birthDateError(birthDate, now: now)
        case .gender: AuthValidator.Profile.genderError(gender)
        }
    }
}
