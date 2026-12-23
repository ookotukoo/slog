import Foundation
import os

/// Черновик новой тренировки, идущей прямо сейчас: переживает закрытие приложения.
/// Состояние таймера отдыха не хранится — после восстановления он idle, замер уже в `rest`.
struct TrainingDraft: Codable, Sendable, Equatable {
    static let currentVersion = 1

    var version: Int = TrainingDraft.currentVersion
    /// Владелец: чужой черновик (другой вход на этом устройстве) не предлагаем.
    var userId: Int
    var trainingDate: Date
    var startTime: Date
    var exercises: [DraftExercise]
    var comment: String
    /// `nil` — не выбран.
    var sRPE: Int?
}

struct DraftExercise: Codable, Sendable, Equatable {
    var id: Int
    var name: String
    var sets: [DraftSet]
}

struct DraftSet: Codable, Sendable, Equatable {
    var weight: Double?
    var repetitions: Int?
    /// Секунды; `nil` — отдых ещё не замерен.
    var rest: Int?
    var isCompleted: Bool
}

protocol DraftStoring: Sendable {
    func save(_ draft: TrainingDraft) async throws
    /// `nil` — черновика нет или он нечитаем.
    func load() async throws -> TrainingDraft?
    func delete() async throws
}

extension DraftStoring {
    /// Черновик, который можно предложить `userId`. Чужой или устаревший удаляется молча.
    func takeRestorableDraft(userId: Int, now: Date = Date()) async -> TrainingDraft? {
        do {
            guard let draft = try await load() else { return nil }
            guard draft.userId == userId, DraftStorage.isRestorable(draft, now: now) else {
                try await delete()
                return nil
            }
            return draft
        } catch {
            Logger.storage.error("Draft check failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

/// Один файл в Documents. Все обращения к файлу — через `shared`, чтобы запись и удаление не гонялись.
actor DraftStorage: DraftStoring {
    static let shared = DraftStorage()

    static let maxAge: TimeInterval = 24 * 60 * 60

    static var defaultFileURL: URL {
        URL.documentsDirectory.appending(path: "draft_training.json")
    }

    private let fileURL: URL

    init(fileURL: URL = DraftStorage.defaultFileURL) {
        self.fileURL = fileURL
    }

    /// Возраст считается от начала тренировки, а не от последнего сохранения черновика.
    /// Ровно 24 часа — уже не восстанавливаем; будущее время старта (перевели часы) — тоже.
    nonisolated static func isRestorable(_ draft: TrainingDraft, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(draft.startTime)
        return age >= 0 && age < maxAge
    }

    func save(_ draft: TrainingDraft) async throws {
        let data = try Self.makeEncoder().encode(draft)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load() async throws -> TrainingDraft? {
        guard FileManager.default.fileExists(atPath: fileURL.path()) else { return nil }
        let data = try Data(contentsOf: fileURL)
        do {
            let draft = try Self.makeDecoder().decode(TrainingDraft.self, from: data)
            guard draft.version == TrainingDraft.currentVersion else {
                Logger.storage.notice("Draft version \(draft.version) is not supported")
                return nil
            }
            return draft
        } catch {
            // Битый файл (оборвалась запись, сменился формат) не должен ронять запуск.
            Logger.storage.error("Draft decode failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func delete() async throws {
        guard FileManager.default.fileExists(atPath: fileURL.path()) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }

    // Не JSONCoding: его кодер пишет даты как YYYY-MM-DD, а здесь нужно точное время старта
    // (ISO-8601 тоже отбросил бы доли секунды).
    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = .sortedKeys
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}
