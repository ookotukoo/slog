import Foundation

/// Черновик `UserProfileInput` для формы: числа хранятся строками, чтобы поле можно было
/// очистить и показать ошибку ввода, а не молча подставить 0.
nonisolated struct ProfileForm: Equatable, Sendable {
    enum Field: Hashable, CaseIterable, Sendable {
        case name, lastName, weight, height, birthDate, gender
    }

    var name = ""
    var lastName = ""
    var weight = ""
    var height = ""
    var birthDate = Date.now
    var gender: Gender = .male

    init() {}

    init(profile: UserProfile) {
        name = profile.name
        lastName = profile.lastName ?? ""
        weight = String(profile.weight)
        height = String(profile.height)
        birthDate = profile.birthDate
        gender = profile.gender
    }

    /// Правила `UsersInSchema` совпадают с шагом онбординга — берём их из `AuthValidator.Profile`.
    func error(for field: Field, now: Date) -> String? {
        switch field {
        case .name: AuthValidator.Profile.nameError(name)
        case .lastName: AuthValidator.Profile.lastNameError(lastName)
        case .weight: AuthValidator.Profile.weightError(weight)
        case .height: AuthValidator.Profile.heightError(height)
        case .birthDate: AuthValidator.Profile.birthDateError(birthDate, now: now)
        case .gender: AuthValidator.Profile.genderError(gender)
        }
    }

    var hasEmptyRequiredFields: Bool {
        [name, weight, height].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// `nil`, если хоть одно поле не прошло валидацию.
    func makeInput(now: Date) -> UserProfileInput? {
        guard Field.allCases.allSatisfy({ error(for: $0, now: now) == nil }),
              let weightValue = AuthValidator.Profile.parseInt(weight),
              let heightValue = AuthValidator.Profile.parseInt(height) else {
            return nil
        }
        let lastNameValue = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        return UserProfileInput(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            // PUT — полная замена: пустая фамилия уходит явным null и очищает её на сервере.
            lastName: lastNameValue.isEmpty ? nil : lastNameValue,
            weight: weightValue,
            height: heightValue,
            birthDate: birthDate,
            gender: gender
        )
    }
}
