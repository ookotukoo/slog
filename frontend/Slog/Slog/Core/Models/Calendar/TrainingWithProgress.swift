import Foundation

/// `CalendarOutWithProgressSchema` — ответ `POST`/`PUT` календаря.
/// На проводе объект плоский: поля тренировки + `progress`.
nonisolated struct TrainingWithProgress: Codable, Sendable, Equatable, Identifiable {
    let training: Training
    /// Рекорды e1RM за эту дату; `e1rmDaily` здесь — прирост к прошлому максимуму, а не абсолют.
    let progress: [E1RMRecord]

    var id: Int { training.id }

    init(training: Training, progress: [E1RMRecord]) {
        self.training = training
        self.progress = progress
    }

    private enum CodingKeys: String, CodingKey {
        case progress
    }

    init(from decoder: Decoder) throws {
        training = try Training(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        progress = try container.decode([E1RMRecord].self, forKey: .progress)
    }

    func encode(to encoder: Encoder) throws {
        try training.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(progress, forKey: .progress)
    }
}
