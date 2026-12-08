import Foundation

// Временно: до Task Final приложение только на русском, а системная
// локаль может резолвиться в английский из-за отсутствия
// CFBundleLocalizations. После миграции в Localizable.xcstrings
// заменить на .current.
nonisolated enum AppLocale {
    static let current = Locale(identifier: "ru_RU")
}

nonisolated enum AppCalendar {
    static let current: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = AppLocale.current
        return cal
    }()
}
