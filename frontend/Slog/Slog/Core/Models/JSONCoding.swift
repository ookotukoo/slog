import Foundation

/// Общие JSON-кодеры для API: snake_case на проводе, даты ISO-8601 с fallback.
nonisolated enum JSONCoding {
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = parseDate(raw) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Неподдерживаемый формат даты: \(raw)"
                )
            }
            return date
        }
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        // Встроенный .convertToSnakeCase превращает `sRPE` в `s_r_p_e`, а бэкенд ждёт `sRPE`.
        encoder.keyEncodingStrategy = .custom { codingPath in
            let key = codingPath.last!
            return SnakeCaseKey(stringValue: snakeCased(key.stringValue))
        }
        // В запросах встречаются только `date` (YYYY-MM-DD): дата рождения, дата тренировки.
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(dayFormatter.string(from: date))
        }
        return encoder
    }

    /// Формат даты в контракте: `date` (`YYYY-MM-DD`) или `date-time` (ISO-8601 без таймзоны).
    enum DateFormat: Sendable {
        case day
        case dateTime
    }

    /// Модели декодируют даты сами, чтобы не зависеть от `dateDecodingStrategy` конкретного декодера.
    static func decodeDate<Key: CodingKey>(
        _ container: KeyedDecodingContainer<Key>,
        forKey key: Key
    ) throws -> Date {
        let raw = try container.decode(String.self, forKey: key)
        guard let date = parseDate(raw) else {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "Неподдерживаемый формат даты: \(raw)"
            )
        }
        return date
    }

    static func string(from date: Date, format: DateFormat) -> String {
        switch format {
        case .day:
            return dayFormatter.string(from: date)
        case .dateTime:
            return dateTimeFormatter.string(from: date)
        }
    }

    static let keysKeptAsIs: Set<String> = ["sRPE"]

    static func snakeCased(_ key: String) -> String {
        guard !keysKeptAsIs.contains(key) else { return key }
        var result = ""
        var previous: Character?
        for character in key {
            if character.isUppercase, let previous, previous.isLowercase || previous.isNumber {
                result.append("_")
            }
            result.append(contentsOf: character.lowercased())
            previous = character
        }
        return result
    }

    static func parseDate(_ raw: String) -> Date? {
        if let date = try? Date(raw, strategy: .iso8601) {
            return date
        }
        if let date = try? Date(raw, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        for formatter in naiveFormatters {
            if let date = formatter.date(from: raw) {
                return date
            }
        }
        return nil
    }

    // Бэкенд отдаёт naive datetime без таймзоны (`2025-01-31T12:34:56.123456`) и даты `YYYY-MM-DD`;
    // трактуем их в локальной таймзоне, чтобы день тренировки не сдвигался.
    private static let naiveFormatters: [DateFormatter] = [
        "yyyy-MM-dd'T'HH:mm:ss.SSSSSS",
        "yyyy-MM-dd'T'HH:mm:ss.SSS",
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy-MM-dd"
    ].map(makeFormatter)

    private static let dayFormatter = makeFormatter("yyyy-MM-dd")

    // DateFormatter хранит доли секунды с точностью до миллисекунд: микросекунды сервера теряются.
    private static let dateTimeFormatter = makeFormatter("yyyy-MM-dd'T'HH:mm:ss.SSSSSS")

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = format
        return formatter
    }
}

private nonisolated struct SnakeCaseKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }
}
