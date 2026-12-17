import Foundation
import Testing
@testable import Capturely

@MainActor @Test func christmasIsSeasonalAndRespectsSavedColors() throws {
    let suite = "ThemePreferencesTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let calendar = Calendar(identifier: .gregorian)
    let december = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 15)))
    let january = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 15)))

    let holiday = ThemePreferences(defaults: defaults, now: december)
    #expect(holiday.isWorkshop)
    #expect(holiday.rgb == 0xE23A3F)
    let regular = ThemePreferences(defaults: defaults, now: january)
    #expect(regular.palette == "graphite")
    #expect(regular.rgb == 0xFFC83D)
    regular.selectPalette("cyberpunk")
    regular.rgb = 0x123456
    let saved = ThemePreferences(defaults: defaults, now: december)
    #expect(saved.isCyberpunk)
    #expect(saved.rgb == 0x123456)
}
