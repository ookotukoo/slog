import Foundation

/// Envelope ошибок FastAPI: `{"detail": "..."}` или `{"detail": [ValidationError]}`.
nonisolated struct APIErrorResponse: Decodable, Sendable, Equatable {
    enum Detail: Sendable, Equatable {
        case message(String)
        case validation([ValidationError])
    }

    let detail: Detail

    /// Текст для пользователя: бизнес-сообщение или склеенные `msg` ошибок валидации.
    var message: String {
        switch detail {
        case .message(let text):
            return text
        case .validation(let errors):
            return errors.map(\.msg).joined(separator: "\n")
        }
    }

    private enum CodingKeys: String, CodingKey {
        case detail
    }

    init(detail: Detail) {
        self.detail = detail
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let text = try? container.decode(String.self, forKey: .detail) {
            detail = .message(text)
        } else {
            detail = .validation(try container.decode([ValidationError].self, forKey: .detail))
        }
    }
}

nonisolated struct ValidationError: Decodable, Sendable, Equatable {
    enum LocationItem: Decodable, Sendable, Equatable {
        case key(String)
        case index(Int)

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let index = try? container.decode(Int.self) {
                self = .index(index)
            } else {
                self = .key(try container.decode(String.self))
            }
        }
    }

    let loc: [LocationItem]
    let msg: String
    let type: String
}
