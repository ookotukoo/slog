import Foundation
import Testing
@testable import Slog

/// Явные ru/en значения каталога, независимо от языка симулятора.
/// `String(localized:locale:)` язык не выбирает (только правила плюралов и форматирование),
/// поэтому берём бандл нужного `.lproj` из приложения-хоста.
enum TestL10n {
    static let ruLocale = Locale(identifier: "ru_RU")
    static let enLocale = Locale(identifier: "en_US")

    static func ru(_ key: StaticString, _ value: String.LocalizationValue = "") -> String {
        String(localized: key, defaultValue: value, bundle: bundle("ru"), locale: ruLocale)
    }

    static func en(_ key: StaticString, _ value: String.LocalizationValue = "") -> String {
        String(localized: key, defaultValue: value, bundle: bundle("en"), locale: enLocale)
    }

    private static func bundle(_ language: String) -> Bundle {
        guard let path = Bundle.main.path(forResource: language, ofType: "lproj"), let bundle = Bundle(path: path) else {
            fatalError("Нет \(language).lproj в бандле приложения")
        }
        return bundle
    }
}

struct LocalizationCatalogTests {

    @Test func authStrings() {
        #expect(TestL10n.ru("auth.login.error.invalid_credentials") == "Неверный логин или пароль.")
        #expect(TestL10n.en("auth.login.error.invalid_credentials") == "Incorrect login or password.")
        #expect(TestL10n.ru("auth.validation.confirmation.mismatch") == "Пароли не совпадают.")
        #expect(TestL10n.en("auth.validation.confirmation.mismatch") == "Passwords don't match.")
        #expect(TestL10n.ru("auth.validation.weight.out_of_range", "\(1) \(699)") == "Вес от 1 до 699 кг.")
        #expect(TestL10n.en("auth.validation.weight.out_of_range", "\(1) \(699)") == "Weight must be 1–699 kg.")
        #expect(TestL10n.ru("auth.validation.name.empty") == "Введите имя.")
        #expect(TestL10n.ru("auth.validation.birth_date.future") == "Дата рождения должна быть в прошлом.")
        #expect(TestL10n.ru("auth.validation.gender.empty") == "Выберите пол.")
    }

    @Test func exercisesStrings() {
        #expect(TestL10n.ru("exercises.type.fallback", "\(99)") == "Тип №99")
        #expect(TestL10n.en("exercises.type.fallback", "\(99)") == "Type #99")
        #expect(TestL10n.ru("exercises.error.system_readonly") == "Нельзя изменить системное упражнение")
        #expect(TestL10n.ru("exercises.form.error.name_empty") == "Введите название")
        #expect(TestL10n.ru("exercises.form.error.type_missing") == "Выберите тип упражнения")
        #expect(TestL10n.ru("exercises.form.error.groups_missing") == "Выберите хотя бы одну группу мышц")
        #expect(TestL10n.ru("exercises.form.error.name_too_long", "\(70)") == "Не больше 70 символов")
        #expect(TestL10n.en("exercises.form.error.name_too_long", "\(70)") == "No more than 70 characters")
        #expect(TestL10n.ru("exercises.form.error.coefficient") == "Коэффициент должен быть больше 0 и не больше 1")
        #expect(TestL10n.ru("exercises.form.title.edit") == "Редактирование")
    }

    @Test func trainingStrings() {
        #expect(TestL10n.ru("training.exercise.default_name", "\(99)") == "Упражнение №99")
        #expect(TestL10n.en("training.exercise.default_name", "\(99)") == "Exercise #99")
        #expect(TestL10n.ru("calendar.day.exercise_fallback", "\(99)") == "Упражнение №99")
        #expect(TestL10n.ru("training.active.title_new") == "Новая тренировка")
        #expect(TestL10n.ru("training.active.title_free") == "Свободная тренировка")
        #expect(TestL10n.en("training.active.title_free") == "Free workout")
    }

    @Test func formatStrings() {
        #expect(TestL10n.ru("calendar.format.weight_kg", "\("62,5")") == "62,5 кг")
        #expect(TestL10n.en("calendar.format.weight_kg", "\("62.5")") == "62.5 kg")
        #expect(TestL10n.ru("analytics.trend.pct_per_week", "\("+0,8")") == "+0,8%/нед")
        #expect(TestL10n.en("analytics.trend.pct_per_week", "\("+0.8")") == "+0.8%/wk")
        #expect(TestL10n.ru("traffic_light.range.between", "\("0,8") \("1,3")") == "от 0,8 до 1,3")
        #expect(TestL10n.en("traffic_light.range.between", "\("0.8") \("1.3")") == "0.8 to 1.3")
        #expect(TestL10n.ru("traffic_light.level.high_risk") == "Высокий риск")
        #expect(TestL10n.en("traffic_light.level.high_risk") == "High risk")
    }

    @Test func analyticsBanners() {
        #expect(TestL10n.ru("analytics.banner.progress").hasPrefix("Прогресс!"))
        #expect(TestL10n.ru("analytics.banner.plateau").hasPrefix("Плато:"))
        #expect(TestL10n.ru("analytics.banner.stagnation").hasPrefix("Стагнация:"))
        #expect(TestL10n.ru("analytics.banner.regress").hasPrefix("Регресс:"))
        #expect(TestL10n.en("analytics.banner.progress").hasPrefix("Progress!"))
    }

    @Test(arguments: [(1, "1 упражнение"), (3, "3 упражнения"), (5, "5 упражнений"),
                      (11, "11 упражнений"), (21, "21 упражнение"), (0, "0 упражнений")])
    func russianExercisesCountPlural(count: Int, expected: String) {
        #expect(TestL10n.ru("templates.exercises_count", "\(count)") == expected)
    }

    @Test(arguments: [(1, "1 exercise"), (3, "3 exercises"), (21, "21 exercises")])
    func englishExercisesCountPlural(count: Int, expected: String) {
        #expect(TestL10n.en("templates.exercises_count", "\(count)") == expected)
    }
}
