import Foundation

nonisolated enum TemplatesFormat {
    /// «1 упражнение», «3 упражнения», «5 упражнений». Плюрализация — в Localizable.xcstrings.
    static func exercisesCount(_ count: Int) -> String {
        String(localized: "templates.exercises_count", defaultValue: "\(count)")
    }
}
