import Foundation

nonisolated enum TemplatesFormat {
    /// «1 упражнение», «3 упражнения», «5 упражнений». Плюрализация вручную до миграции в xcstrings (Task Final).
    static func exercisesCount(_ count: Int) -> String {
        let mod100 = count % 100
        let mod10 = count % 10
        let word: String
        if (11...14).contains(mod100) {
            word = "упражнений"
        } else if mod10 == 1 {
            word = "упражнение"
        } else if (2...4).contains(mod10) {
            word = "упражнения"
        } else {
            word = "упражнений"
        }
        return "\(count) \(word)"
    }
}
