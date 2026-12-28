import Foundation

// Единая точка локали UI: строки в Localizable.xcstrings (ru, en),
// локализации объявлены в проекте, поэтому Locale.current резолвится
// в язык системы и даты/числа совпадают с языком строк.
nonisolated enum AppLocale {
    static let current = Locale.current
}

nonisolated enum AppCalendar {
    static let current: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = AppLocale.current
        return cal
    }()
}
