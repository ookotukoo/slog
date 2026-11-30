import Foundation

/// `GenderEnum`.
nonisolated enum Gender: Codable, Sendable, Hashable {
    case male
    case female
    case unknown(String)

    init(rawValue: String) {
        switch rawValue {
        case "M": self = .male
        case "F": self = .female
        default: self = .unknown(rawValue)
        }
    }

    var rawValue: String {
        switch self {
        case .male: return "M"
        case .female: return "F"
        case .unknown(let value): return value
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: try container.decode(String.self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
