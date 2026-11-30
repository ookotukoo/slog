import Foundation

/// `UsersSchema` — профиль пользователя (`GET/PUT /user/`, `POST /signup/profile/`).
nonisolated struct UserProfile: Codable, Sendable, Equatable, Identifiable {
    let id: Int
    let name: String
    let lastName: String?
    let weight: Int
    let height: Int
    /// На проводе — поле `age`, но это дата рождения.
    let birthDate: Date
    let gender: Gender

    init(id: Int, name: String, lastName: String?, weight: Int, height: Int, birthDate: Date, gender: Gender) {
        self.id = id
        self.name = name
        self.lastName = lastName
        self.weight = weight
        self.height = height
        self.birthDate = birthDate
        self.gender = gender
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, lastName, weight, height, gender
        case birthDate = "age"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        lastName = try container.decodeIfPresent(String.self, forKey: .lastName)
        weight = try container.decode(Int.self, forKey: .weight)
        height = try container.decode(Int.self, forKey: .height)
        birthDate = try JSONCoding.decodeDate(container, forKey: .birthDate)
        gender = try container.decode(Gender.self, forKey: .gender)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        // В схеме `last_name` обязателен, но nullable — пишем явный null.
        try container.encode(lastName, forKey: .lastName)
        try container.encode(weight, forKey: .weight)
        try container.encode(height, forKey: .height)
        try container.encode(JSONCoding.string(from: birthDate, format: .day), forKey: .birthDate)
        try container.encode(gender, forKey: .gender)
    }
}
