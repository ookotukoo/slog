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
            if trimmed.isEmpty { return "Введите email." }
            if trimmed.count > loginMaxLength { return "Email не длиннее \(loginMaxLength) символов." }
            if trimmed.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s]+/) == nil { return "Некорректный email." }
            return nil
        }

        static func passwordError(_ password: String) -> String? {
            if password.isEmpty { return "Введите пароль." }
            if password.count > passwordMaxLength { return "Пароль не длиннее \(passwordMaxLength) символов." }
            return nil
        }

        /// В контракте подтверждения нет — это защита от опечатки в пароле, который нигде не виден.
        static func confirmationError(password: String, confirmation: String) -> String? {
            if confirmation.isEmpty { return "Повторите пароль." }
            if confirmation != password { return "Пароли не совпадают." }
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
            if trimmed.isEmpty { return "Введите имя." }
            if trimmed.count > nameMaxLength { return "Имя не длиннее \(nameMaxLength) символов." }
            return nil
        }

        static func lastNameError(_ lastName: String) -> String? {
            let trimmed = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count > lastNameMaxLength { return "Фамилия не длиннее \(lastNameMaxLength) символов." }
            return nil
        }

        static func weightError(_ raw: String) -> String? {
            guard let value = parseInt(raw) else { return "Введите вес целым числом." }
            guard weightRange.contains(value) else {
                return "Вес от \(weightRange.lowerBound) до \(weightRange.upperBound) кг."
            }
            return nil
        }

        static func heightError(_ raw: String) -> String? {
            guard let value = parseInt(raw) else { return "Введите рост целым числом." }
            guard heightRange.contains(value) else {
                return "Рост от \(heightRange.lowerBound) до \(heightRange.upperBound) см."
            }
            return nil
        }

        static func birthDateError(_ date: Date, now: Date = .now) -> String? {
            date < now ? nil : "Дата рождения должна быть в прошлом."
        }

        /// `GenderEnum` допускает только `M` и `F`.
        static func genderError(_ gender: Gender) -> String? {
            switch gender {
            case .male, .female: nil
            case .unknown: "Выберите пол."
            }
        }

        static func parseInt(_ raw: String) -> Int? {
            Int(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
