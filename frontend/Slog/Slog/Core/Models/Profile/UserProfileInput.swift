import Foundation

/// `UsersInSchema` — тело `POST /signup/profile/` и `PUT /user/` (полная замена).
nonisolated struct UserProfileInput: Codable, Sendable, Equatable {
    let name: String
    let lastName: String?
    /// Кг, целое.
    let weight: Int
    /// См, целое.
    let height: Int
    /// На проводе — поле `age`, но это дата рождения, а не возраст.
    let birthDate: Date
    let gender: Gender

    init(name: String, lastName: String?, weight: Int, height: Int, birthDate: Date, gender: Gender) {
        self.name = name
        self.lastName = lastName
        self.weight = weight
        self.height = height
        self.birthDate = birthDate
        self.gender = gender
    }

    private enum CodingKeys: String, CodingKey {
        case name, lastName, weight, height, gender
        case birthDate = "age"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        lastName = try container.decodeIfPresent(String.self, forKey: .lastName)
        weight = try container.decode(Int.self, forKey: .weight)
        height = try container.decode(Int.self, forKey: .height)
        birthDate = try JSONCoding.decodeDate(container, forKey: .birthDate)
        gender = try container.decode(Gender.self, forKey: .gender)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        // PUT /user/ — полная замена: явный null очищает фамилию.
        try container.encode(lastName, forKey: .lastName)
        try container.encode(weight, forKey: .weight)
        try container.encode(height, forKey: .height)
        try container.encode(JSONCoding.string(from: birthDate, format: .day), forKey: .birthDate)
        try container.encode(gender, forKey: .gender)
    }
}
