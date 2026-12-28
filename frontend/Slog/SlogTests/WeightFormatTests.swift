import Foundation
import Testing
@testable import Slog

struct WeightFormatTests {
    private let ru = Locale(identifier: "ru_RU")

    // MARK: - parseWeight

    @Test(arguments: [("62,5", 62.5), ("62.5", 62.5), ("0,5", 0.5), ("0.5", 0.5), (" 60 ", 60.0), ("0", 0.0)])
    func parsesCommaAndDot(text: String, expected: Double) {
        #expect(WeightFormat.parseWeight(text, locale: ru) == expected)
        #expect(WeightFormat.parseWeight(text, locale: Locale(identifier: "en_US")) == expected)
    }

    @Test(arguments: ["", "  ", "abc", "1,2,3", "1.2.3", "-5"])
    func rejectsInvalid(text: String) {
        #expect(WeightFormat.parseWeight(text, locale: ru) == nil)
    }

    @Test func parseRoundsToHundredths() {
        #expect(WeightFormat.parseWeight("2,555", locale: ru) == 2.56)
        #expect(WeightFormat.parseWeight("62,499", locale: ru) == 62.5)
    }

    @Test func parseUsesAppLocaleByDefault() {
        #expect(WeightFormat.parseWeight("62,5") == WeightFormat.parseWeight("62,5", locale: AppLocale.current))
    }

    // MARK: - parseDecimal

    @Test func parseDecimalKeepsPrecisionAndSign() {
        #expect(WeightFormat.parseDecimal("0,333", locale: ru) == 0.333)
        #expect(WeightFormat.parseDecimal("-5", locale: ru) == -5)
        #expect(WeightFormat.parseDecimal("1,2,3", locale: ru) == nil)
    }

    // MARK: - formatWeight

    @Test func formatsWithCommaWithoutTrailingZeros() {
        #expect(WeightFormat.formatWeight(62.5, locale: ru) == "62,5")
        #expect(WeightFormat.formatWeight(62.0, locale: ru) == "62")
        #expect(WeightFormat.formatWeight(0.01, locale: ru) == "0,01")
        #expect(WeightFormat.formatWeight(1250.5, locale: ru) == "1250,5")
    }

    @Test func formatRoundsToHundredths() {
        #expect(WeightFormat.formatWeight(62.499, locale: ru) == "62,5")
        #expect(WeightFormat.formatWeight(0.333, locale: ru) == "0,33")
        #expect(WeightFormat.formatWeight(0.004, locale: ru) == "0")
    }

    @Test func formatUsesAppLocaleByDefault() {
        #expect(WeightFormat.formatWeight(62.5) == WeightFormat.formatWeight(62.5, locale: AppLocale.current))
    }

    // MARK: - roundToHundredths

    @Test func roundsToHundredths() {
        #expect(WeightFormat.roundToHundredths(0.1 + 0.2) == 0.3)
        #expect(WeightFormat.roundToHundredths(62.499) == 62.5)
        #expect(WeightFormat.roundToHundredths(62.0) == 62)
        #expect(WeightFormat.roundToHundredths(0.004) == 0)
    }
}
