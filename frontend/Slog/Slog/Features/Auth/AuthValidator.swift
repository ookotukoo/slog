import Foundation

/// Клиентская валидация по ограничениям контракта (п. 4.1). Правила разделены по шагам онбординга.
/// Каждая функция возвращает текст ошибки для инлайн-показа или `nil`, если поле корректно.
nonisolated enum AuthValidator {

    /// `UserCredentialsInSchema` — шаг 1.
    enum Credentials {
        static let loginMaxLength = 50
        static let passwordMaxLength = 255

        static func loginError(_ login: String) -> String? {
            let trimmed = login.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return String(localized: "auth.validation.login.empty") }
            if trimmed.count > loginMaxLength {
                return String(localized: "auth.validation.login.too_long", defaultValue: "\(loginMaxLength)")
            }
            if trimmed.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s]+/) == nil {
                return String(localized: "auth.validation.login.invalid")
            }
            return nil
        }

        static func passwordError(_ password: String) -> String? {
            if password.isEmpty { return String(localized: "auth.validation.password.empty") }
            if password.count > passwordMaxLength {
                return String(localized: "auth.validation.password.too_long", defaultValue: "\(passwordMaxLength)")
            }
            return nil
        }

        /// В контракте подтверждения нет — это защита от опечатки в пароле, который нигде не виден.
        static func confirmationError(password: String, confirmation: String) -> String? {
            if confirmation.isEmpty { return String(localized: "auth.validation.confirmation.empty") }
            if confirmation != password { return String(localized: "auth.validation.confirmation.mismatch") }
            return nil
        }
    }

    /// `UsersInSchema` — шаг 2.
    enum Profile {
        static let nameMaxLength = 50
        static let lastNameMaxLength = 70
        /// Границы в контракте исключающие: `0 < weight < 700`, `30 < height < 300`.
        static let weightRange = 1...699
        static let heightRange = 31...299

        static func nameError(_ name: String) -> String? {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return String(localized: "auth.validation.name.empty") }
            if trimmed.count > nameMaxLength {
                return String(localized: "auth.validation.name.too_long", defaultValue: "\(nameMaxLength)")
            }
            return nil
        }

        static func lastNameError(_ lastName: String) -> String? {
            let trimmed = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count > lastNameMaxLength {
                return String(localized: "auth.validation.last_name.too_long", defaultValue: "\(lastNameMaxLength)")
            }
            return nil
        }

        static func weightError(_ raw: String) -> String? {
            guard let value = parseInt(raw) else { return String(localized: "auth.validation.weight.not_integer") }
            guard weightRange.contains(value) else {
                return String(
                    localized: "auth.validation.weight.out_of_range",
                    defaultValue: "\(weightRange.lowerBound) \(weightRange.upperBound)"
                )
            }
            return nil
        }

        static func heightError(_ raw: String) -> String? {
            guard let value = parseInt(raw) else { return String(localized: "auth.validation.height.not_integer") }
            guard heightRange.contains(value) else {
                return String(
                    localized: "auth.validation.height.out_of_range",
                    defaultValue: "\(heightRange.lowerBound) \(heightRange.upperBound)"
                )
            }
            return nil
        }

        static func birthDateError(_ date: Date, now: Date = .now) -> String? {
            date < now ? nil : String(localized: "auth.validation.birth_date.future")
        }

        /// `GenderEnum` допускает только `M` и `F`.
        static func genderError(_ gender: Gender) -> String? {
            switch gender {
            case .male, .female: nil
            case .unknown: String(localized: "auth.validation.gender.empty")
            }
        }

        static func parseInt(_ raw: String) -> Int? {
            Int(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
