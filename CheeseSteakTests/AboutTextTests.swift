//
//  AboutTextTests.swift
//  CheeseSteakTests
//

import Foundation
import Testing

struct AboutTextTests {

    /// The LICENSE file at the repository root, found relative to this source file.
    private func licenseFile() throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("LICENSE")
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test func licenseMatchesRepositoryLicenseFile() throws {
        let file = try licenseFile().trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(AboutText.license == file)
    }

    @Test func licenseIsMIT() {
        #expect(AboutText.license.hasPrefix("MIT License"))
        #expect(AboutText.copyright.contains("MIT License"))
    }

    @Test func copyrightNamesTheSameHolderAndYearAsTheLicense() {
        #expect(AboutText.license.contains("Copyright (c) 2026 Alberth Matos"))
        #expect(AboutText.copyright.contains("2026 Alberth Matos"))
    }

    @Test func purposeIsNotEmpty() {
        #expect(!AboutText.purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
