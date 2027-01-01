//
//  SavedSerialsTests.swift
//  YubiGPGToggleTests
//

import Foundation
import Testing

struct SavedSerialsTests {

    /// Runs `body` with empty settings that are deleted afterwards.
    private func withDefaults(_ body: (UserDefaults) -> Void) throws {
        let suiteName = "SavedSerialsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        body(defaults)
    }

    @Test func readsValidSerials() throws {
        try withDefaults { defaults in
            defaults.set(32_146_072, forKey: "one")
            defaults.set([13_125_942, 32_146_072], forKey: "many")
            #expect(defaults.serial(forKey: "one") == 32_146_072)
            #expect(defaults.serials(forKey: "many") == [13_125_942, 32_146_072])
        }
    }

    @Test(arguments: [-1, Int(UInt32.max) + 1])
    func ignoresOutOfRangeSerials(bad: Int) throws {
        try withDefaults { defaults in
            defaults.set(bad, forKey: "one")
            defaults.set([bad, 32_146_072], forKey: "many")
            #expect(defaults.serial(forKey: "one") == nil)
            #expect(defaults.serials(forKey: "many") == [32_146_072])
        }
    }

    @Test func missingSettingsAreEmpty() throws {
        try withDefaults { defaults in
            #expect(defaults.serial(forKey: "one") == nil)
            #expect(defaults.serials(forKey: "many") == [])
        }
    }
}
